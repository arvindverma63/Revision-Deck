<?php
// POST /api/chat/forward
//   {items:   [{source: "group"|"dm", id: <message id>}, ...]   (up to 50, any chats I can read)
//    targets: [{type: "group", id: <group id>} | {type: "dm", id: "<user id>"}, ...]   (up to 10)}
// Copies each message (text, photo, video or file) into every target, oldest first, marked
// "Forwarded from <original author>". Videos and files share the original upload. Polls are skipped.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$items   = is_array($input['items'] ?? null) ? $input['items'] : [];
$targets = is_array($input['targets'] ?? null) ? $input['targets'] : [];

if (!$items) sendError('Choose messages to forward');
if (!$targets) sendError('Choose a chat to forward to');
if (count($items) > 50) sendError('You can forward up to 50 messages at a time');
if (count($targets) > 10) sendError('You can forward to up to 10 chats at a time');

$db = getDB();

// ---- Sources: messages I can read ----
$groupIds = [];
$dmIds = [];
foreach ($items as $it) {
    $id = (int) ($it['id'] ?? 0);
    if ($id <= 0) continue;
    if (($it['source'] ?? '') === 'group') $groupIds[$id] = $id;
    elseif (($it['source'] ?? '') === 'dm') $dmIds[$id] = $id;
}

$sources = [];
$skipped = 0;
if ($groupIds) {
    $in = implode(',', array_fill(0, count($groupIds), '?'));
    $st = $db->prepare("SELECT id, group_id, user_name, message, msg_type, image_url, media_id, forwarded_from, created_at
                        FROM group_messages WHERE id IN ($in)");
    $st->execute(array_values($groupIds));
    $member = [];
    foreach ($st->fetchAll() as $r) {
        $gid = (int) $r['group_id'];
        if (!isset($member[$gid])) {
            $m = $db->prepare('SELECT 1 FROM group_members WHERE group_id = ? AND user_id = ?');
            $m->execute([$gid, $uid]);
            $member[$gid] = (bool) $m->fetchColumn();
        }
        if (!$member[$gid]) sendError('You can forward only messages from your chats', 403);
        if (!in_array($r['msg_type'], ['text', 'image', 'video', 'file'], true)) {
            $skipped++; // polls, quizzes and battles
            continue;
        }
        $sources[] = [
            'at'      => (string) $r['created_at'],
            'key'     => 'g' . $r['id'],
            'author'  => trim((string) ($r['forwarded_from'] ?? '')) ?: ((string) $r['user_name'] ?: 'Student'),
            'message' => (string) $r['message'],
            'image'   => trim((string) ($r['image_url'] ?? '')),
            'media'   => (int) ($r['media_id'] ?? 0),
            'type'    => $r['msg_type'],
        ];
    }
}
if ($dmIds) {
    $in = implode(',', array_fill(0, count($dmIds), '?'));
    $st = $db->prepare("SELECT d.id, d.sender_id, d.receiver_id, d.message, d.image_url, d.media_id, d.forwarded_from,
                               d.deleted_by_sender, d.deleted_by_receiver, d.created_at, u.name AS sender_name
                        FROM direct_messages d LEFT JOIN users u ON u.id = d.sender_id WHERE d.id IN ($in)");
    $st->execute(array_values($dmIds));
    foreach ($st->fetchAll() as $r) {
        $mine = $r['sender_id'] === $uid;
        if (!$mine && $r['receiver_id'] !== $uid) sendError('You can forward only messages from your chats', 403);
        if (($mine && $r['deleted_by_sender']) || (!$mine && $r['deleted_by_receiver'])) continue;
        $sources[] = [
            'at'      => (string) $r['created_at'],
            'key'     => 'd' . $r['id'],
            'author'  => trim((string) ($r['forwarded_from'] ?? '')) ?: (trim((string) $r['sender_name']) ?: 'Student'),
            'message' => (string) $r['message'],
            'image'   => trim((string) ($r['image_url'] ?? '')),
            'media'   => (int) ($r['media_id'] ?? 0),
            'type'    => null,
        ];
    }
}
if (!$sources) sendError($skipped ? 'Polls and quizzes cannot be forwarded' : 'Nothing to forward');
usort($sources, fn($a, $b) => [$a['at'], $a['key']] <=> [$b['at'], $b['key']]);

// Media kinds for the copies (video / file); expired uploads are still copied and show as expired.
$mediaIds = array_values(array_unique(array_filter(array_map(fn($s) => $s['media'], $sources))));
$kinds = [];
if ($mediaIds) {
    $in = implode(',', array_fill(0, count($mediaIds), '?'));
    $k = $db->prepare("SELECT id, kind FROM chat_media WHERE id IN ($in)");
    $k->execute($mediaIds);
    foreach ($k->fetchAll() as $r) $kinds[(int) $r['id']] = (string) $r['kind'];
}

// ---- Targets: chats I can write to (checked before anything is sent) ----
$groupTargets = [];
$dmTargets = [];
foreach ($targets as $t) {
    if (($t['type'] ?? '') === 'group') {
        $gid = (int) ($t['id'] ?? 0);
        if ($gid <= 0) continue;
        $m = $db->prepare('SELECT g.name FROM group_members gm JOIN study_groups g ON g.id = gm.group_id
                           WHERE gm.group_id = ? AND gm.user_id = ?');
        $m->execute([$gid, $uid]);
        $name = $m->fetchColumn();
        if ($name === false) sendError('You are not a member of that group', 403);
        $groupTargets[$gid] = (string) $name ?: 'Study group';
    } elseif (($t['type'] ?? '') === 'dm') {
        $peer = trim((string) ($t['id'] ?? ''));
        if ($peer === '' || $peer === $uid) continue;
        $p = $db->prepare('SELECT id, fcm_token, blocked_at FROM users WHERE id = ?');
        $p->execute([$peer]);
        $row = $p->fetch();
        if (!$row || !empty($row['blocked_at'])) sendError('That person is not available', 404);
        $dmTargets[$peer] = trim((string) ($row['fcm_token'] ?? ''));
    }
}
if (!$groupTargets && !$dmTargets) sendError('Choose a chat to forward to');

$myName = resolveSenderName($db, $uid);
$count  = count($sources);
$label  = function (array $s) use ($kinds): string {
    $media = $s['media'] > 0 ? ['kind' => $kinds[$s['media']] ?? 'file', 'name' => ''] : null;
    if ($media) return chatMediaLabel($media, $s['message']);
    return $s['message'] !== '' ? $s['message'] : 'Photo';
};
$summary = $count === 1 ? 'Forwarded: ' . $label($sources[0]) : "Forwarded $count messages";
$summary = mb_substr($summary, 0, 180, 'UTF-8');

$sent = ['groups' => [], 'dms' => []];

$insG = $db->prepare(
    'INSERT INTO group_messages (group_id, user_id, user_name, message, msg_type, image_url, media_id, forwarded_from, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
);
foreach ($groupTargets as $gid => $gName) {
    $last = 0;
    foreach ($sources as $s) {
        $type = $s['media'] > 0 ? ($kinds[$s['media']] ?? 'file') : ($s['type'] === 'image' ? 'image' : 'text');
        $insG->execute([$gid, $uid, $myName, $s['message'], $type, $s['image'] !== '' ? $s['image'] : null,
            $s['media'] > 0 ? $s['media'] : null, mb_substr($s['author'], 0, 120, 'UTF-8')]);
        $last = (int) $db->lastInsertId();
    }
    $sent['groups'][] = ['group_id' => $gid, 'last_id' => $last];
    // "file" makes open chats fetch the new messages instead of reading one from the push.
    $data = [
        'type' => 'group_chat', 'group_id' => (string) $gid, 'message_id' => (string) $last, 'msg_type' => 'file',
        'user_id' => $uid, 'user_name' => $myName, 'message' => '', 'image_url' => '', 'reply_to' => '',
        'created_at' => gmdate('Y-m-d\TH:i:s\Z'),
    ];
    fcmSendTopic("group_$gid", $data);
    if (fcmConfigured()) {
        $tok = $db->prepare(
            "SELECT u.fcm_token FROM group_members gm JOIN users u ON u.id = gm.user_id
             WHERE gm.group_id = ? AND gm.user_id != ? AND u.fcm_token IS NOT NULL AND u.fcm_token != '' LIMIT 30"
        );
        $tok->execute([$gid, $uid]);
        foreach ($tok->fetchAll(PDO::FETCH_COLUMN) as $t) {
            fcmSendToken($t, $data, ['title' => $gName, 'body' => "$myName: $summary"]);
        }
    }
}

$insD = $db->prepare(
    'INSERT INTO direct_messages (sender_id, receiver_id, message, image_url, media_id, forwarded_from, created_at)
     VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
);
foreach ($dmTargets as $peer => $peerToken) {
    $last = 0;
    foreach ($sources as $s) {
        $insD->execute([$uid, $peer, $s['message'], $s['image'] !== '' ? $s['image'] : null,
            $s['media'] > 0 ? $s['media'] : null, mb_substr($s['author'], 0, 120, 'UTF-8')]);
        $last = (int) $db->lastInsertId();
    }
    $sent['dms'][] = ['peer_id' => $peer, 'last_id' => $last];
    $topic = dmFcmTopic($uid, $peer);
    $data = [
        'type' => 'direct_chat', 'dm_topic' => $topic, 'message_id' => (string) $last, 'sender_id' => $uid,
        'receiver_id' => $peer, 'user_name' => $myName, 'user_avatar' => '', 'message' => '', 'image_url' => '',
        'msg_type' => 'file', 'reply_to' => '', 'created_at' => gmdate('Y-m-d\TH:i:s\Z'),
    ];
    fcmSendTopic($topic, $data);
    if ($peerToken !== '' && !isDmMuted($db, $peer, $uid)) {
        fcmSendToken($peerToken, $data, ['title' => $myName, 'body' => $summary]);
    }
}

$chats = count($groupTargets) + count($dmTargets);
sendSuccess(
    ['forwarded' => $count, 'skipped' => $skipped, 'chats' => $chats, 'sent' => $sent],
    $count === 1 ? "Forwarded to $chats chat" . ($chats === 1 ? '' : 's') : "Forwarded $count messages to $chats chat" . ($chats === 1 ? '' : 's')
);
