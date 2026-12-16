<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_meta.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
$afterId = max(0, (int) ($_GET['after_id'] ?? 0));
$extraPollIdsRaw = trim((string) ($_GET['poll_ids'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$cols = groupMessageSelectCols();
if ($afterId > 0) {
    $stmt = $db->prepare("SELECT $cols FROM group_messages WHERE group_id = ? AND id > ? ORDER BY id ASC LIMIT 100");
    $stmt->execute([$groupId, $afterId]);
    $rows = $stmt->fetchAll();
} else {
    $stmt = $db->prepare(
        "SELECT * FROM (SELECT $cols FROM group_messages WHERE group_id = ? ORDER BY id DESC LIMIT 100) sub ORDER BY id ASC"
    );
    $stmt->execute([$groupId]);
    $rows = $stmt->fetchAll();
}

$rows = withChatMedia($db, $rows);
$msgPollIds = array_filter(array_map(fn($r) => (int) ($r['poll_id'] ?? 0), $rows));
$extraPollIds = $extraPollIdsRaw !== ''
    ? array_filter(array_map('intval', explode(',', $extraPollIdsRaw)), fn($v) => $v > 0)
    : [];
$pollsById = loadPollsByIds($db, array_merge($msgPollIds, $extraPollIds), $uid);
$avatarsById = loadUserAvatarsByIds($db, array_map(fn($r) => $r['user_id'] ?? '', $rows));
$repliesById = loadGroupReplyPreviews($db, $groupId, array_map(fn($r) => (int) ($r['reply_to_id'] ?? 0), $rows));

$messages = array_map(function ($r) use ($pollsById, $avatarsById, $repliesById) {
    $pid = (int) ($r['poll_id'] ?? 0);
    $rid = (int) ($r['reply_to_id'] ?? 0);
    return formatGroupMessageRow(
        $r,
        $pid > 0 ? ($pollsById[$pid] ?? null) : null,
        $avatarsById[$r['user_id']] ?? null,
        $rid > 0 ? ($repliesById[$rid] ?? null) : null
    );
}, $rows);

// The chat is open: I'm online and have read up to the latest message.
touchLastSeen($db, $uid);
$winStmt = $db->prepare('SELECT id FROM group_messages WHERE group_id = ? ORDER BY id DESC LIMIT 100');
$winStmt->execute([$groupId]);
$windowIds = array_map('intval', $winStmt->fetchAll(PDO::FETCH_COLUMN));
if ($windowIds && markGroupRead($db, $groupId, $uid, $windowIds[0])) {
    fcmSendTopic("group_$groupId", [
        'type'      => 'group_receipt',
        'group_id'  => (string) $groupId,
        'reader_id' => $uid,
    ]);
}

try {
    $onlineStmt = $db->prepare(
        'SELECT COUNT(*) FROM group_members m JOIN users u ON u.id = m.user_id
         WHERE m.group_id = ? AND m.user_id != ? AND u.show_last_seen = 1
           AND u.last_seen_at >= UTC_TIMESTAMP() - INTERVAL ' . ONLINE_WINDOW_SEC . ' SECOND'
    );
    $onlineStmt->execute([$groupId, $uid]);
    $onlineCount = (int) $onlineStmt->fetchColumn();
} catch (Throwable $e) {
    $onlineCount = 0;
}

$updatedPolls = [];
foreach ($extraPollIds as $pid) {
    if (isset($pollsById[$pid]) && $pollsById[$pid]['group_id'] === $groupId) {
        $updatedPolls[] = $pollsById[$pid];
    }
}

sendSuccess([
    'messages'    => $messages,
    'polls'       => $updatedPolls,
    // Reactions for the latest 100 messages, so changes on older messages sync too.
    'reactions'    => reactionsMapJson(loadReactions($db, 'group', $windowIds, $uid)),
    'reactions_from_id' => $windowIds ? (int) end($windowIds) : 0,
    'receipts'     => groupReceipts($db, $groupId, $uid),
    'online_count' => $onlineCount,
    'fcm_topic'   => "group_$groupId",
    'fcm_enabled' => fcmConfigured(),
]);
