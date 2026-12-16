<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/chat_media.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid = authenticate();
$db  = getDB();

// 1) Active match rows involving this user (accepted or pending)
$mStmt = $db->prepare(
    "SELECT id, user_id, matched_user_id, status,
            DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM matches
     WHERE (user_id = ? OR matched_user_id = ?) AND status != 'rejected'
     ORDER BY id DESC"
);
$mStmt->execute([$uid, $uid]);
$matchByPeer = [];
foreach ($mStmt->fetchAll() as $m) {
    $peerId = $m['user_id'] === $uid ? $m['matched_user_id'] : $m['user_id'];
    if (!isset($matchByPeer[$peerId])) {
        $matchByPeer[$peerId] = [
            'status'     => $m['status'],
            'direction'  => $m['user_id'] === $uid ? 'outgoing' : 'incoming',
            'created_at' => $m['created_at'],
        ];
    }
}

// 2) Latest direct message per peer (ignoring messages deleted by this user)
$dmStmt = $db->prepare(
    "SELECT CASE WHEN sender_id = ? THEN receiver_id ELSE sender_id END AS peer_id,
            MAX(id) AS last_id
     FROM direct_messages
     WHERE (sender_id = ? AND deleted_by_sender = 0)
        OR (receiver_id = ? AND deleted_by_receiver = 0)
     GROUP BY peer_id"
);
$dmStmt->execute([$uid, $uid, $uid]);
$dmPairs = $dmStmt->fetchAll();

$dmByPeer = [];
if (!empty($dmPairs)) {
    $lastIds = array_map(fn($p) => (int) $p['last_id'], $dmPairs);
    $in      = implode(',', array_fill(0, count($lastIds), '?'));
    $msgStmt = $db->prepare(
        "SELECT id, sender_id, receiver_id, message, image_url, media_id, delivered_at, read_at,
                DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
         FROM direct_messages WHERE id IN ($in)"
    );
    $msgStmt->execute($lastIds);
    foreach (withChatMedia($db, $msgStmt->fetchAll()) as $msg) {
        $peerId = $msg['sender_id'] === $uid ? $msg['receiver_id'] : $msg['sender_id'];
        $dmByPeer[$peerId] = $msg;
    }
}

// 3) Unread messages per peer (sent to me, not yet read).
$unreadByPeer = [];
try {
    $unStmt = $db->prepare(
        'SELECT sender_id, COUNT(*) AS n FROM direct_messages
         WHERE receiver_id = ? AND read_at IS NULL AND deleted_by_receiver = 0
         GROUP BY sender_id'
    );
    $unStmt->execute([$uid]);
    foreach ($unStmt->fetchAll() as $r) $unreadByPeer[$r['sender_id']] = (int) $r['n'];
} catch (Throwable $e) {}

// My own "last seen" setting: like WhatsApp, if I hide mine I don't see others' either.
$iShowLastSeen = true;
try {
    $meStmt = $db->prepare('SELECT show_last_seen FROM users WHERE id = ?');
    $meStmt->execute([$uid]);
    $iShowLastSeen = !empty($meStmt->fetchColumn());
} catch (Throwable $e) {}

$allPeerIds = array_values(array_unique(array_merge(array_keys($matchByPeer), array_keys($dmByPeer))));
if (empty($allPeerIds)) {
    sendSuccess(['incoming' => [], 'contacts' => []]);
}

$uIn = implode(',', array_fill(0, count($allPeerIds), '?'));
$uStmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
            u.level, u.study_time, u.study_style, u.streak, u.is_public,
            (u.is_pro = 1 AND (u.pro_expires_at IS NULL OR u.pro_expires_at > UTC_TIMESTAMP())) AS is_pro,
            u.last_seen_at, u.show_last_seen,
            (u.last_seen_at IS NOT NULL AND u.last_seen_at >= UTC_TIMESTAMP() - INTERVAL " . ONLINE_WINDOW_SEC . " SECOND) AS is_online,
            EXISTS(SELECT 1 FROM user_stories s WHERE s.user_id = u.id AND s.expires_at > UTC_TIMESTAMP()) AS has_story
     FROM users u WHERE u.id IN ($uIn)"
);
$uStmt->execute($allPeerIds);
$usersById = [];
foreach ($uStmt->fetchAll() as $u) {
    $u['is_public'] = (bool) ($u['is_public'] ?? 1);
    $u['is_pro']    = (bool) ($u['is_pro'] ?? 0);
    $usersById[$u['id']] = $u;
}

$mutedMap = dmMutedPeersMap($db, $uid);
$incoming = [];
$contacts = [];

foreach ($allPeerIds as $peerId) {
    $user = $usersById[$peerId] ?? null;
    if (!$user) continue;

    $hasStory = (bool) ($user['has_story'] ?? false);
    $hidden   = !$iShowLastSeen || empty($user['show_last_seen']);
    $presence = [
        'online'    => !$hidden && !empty($user['is_online']),
        'last_seen' => $hidden ? null : chatIso($user['last_seen_at']),
        'hidden'    => $hidden,
    ];
    unset($user['has_story'], $user['last_seen_at'], $user['show_last_seen'], $user['is_online']);

    $match = $matchByPeer[$peerId] ?? null;
    $dm    = $dmByPeer[$peerId] ?? null;

    $entry = [
        'user'            => $user,
        'has_story'       => $hasStory,
        'match_status'    => $match['status'] ?? null,
        'match_direction' => $match['direction'] ?? null,
        'last_message'    => $dm ? (!empty($dm['media']) ? chatMediaLabel($dm['media'], (string) $dm['message'])
                                           : ($dm['message'] ?: ($dm['image_url'] ? 'Photo' : ''))) : null,
        'last_at'         => $dm ? $dm['created_at'] : ($match['created_at'] ?? null),
        'last_from_me'    => $dm ? ($dm['sender_id'] === $uid) : false,
        'has_dm'          => $dm !== null,
        'is_muted'        => !empty($mutedMap[$peerId]),
        'unread'          => $unreadByPeer[$peerId] ?? 0,
        'presence'        => $presence,
        // Ticks on my last message: sent, delivered or read.
        'last_status'     => ($dm && $dm['sender_id'] === $uid)
            ? (!empty($dm['read_at']) ? 'read' : (!empty($dm['delivered_at']) ? 'delivered' : 'sent'))
            : null,
    ];

    if ($match && $match['status'] === 'pending' && $match['direction'] === 'incoming' && !$dm) {
        $incoming[] = $entry;
    } else {
        $contacts[] = $entry;
    }
}

usort($contacts, function ($a, $b) {
    if ($a['has_dm'] !== $b['has_dm']) {
        return ((int) $b['has_dm']) <=> ((int) $a['has_dm']);
    }
    return strcmp((string) ($b['last_at'] ?? ''), (string) ($a['last_at'] ?? ''));
});

usort($incoming, fn($a, $b) => strcmp((string) ($b['last_at'] ?? ''), (string) ($a['last_at'] ?? '')));

sendSuccess([
    'incoming' => $incoming,
    'contacts' => $contacts,
]);
