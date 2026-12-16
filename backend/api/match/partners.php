<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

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
        "SELECT id, sender_id, receiver_id, message, image_url, media_id,
                DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
         FROM direct_messages WHERE id IN ($in)"
    );
    $msgStmt->execute($lastIds);
    foreach (withChatMedia($db, $msgStmt->fetchAll()) as $msg) {
        $peerId = $msg['sender_id'] === $uid ? $msg['receiver_id'] : $msg['sender_id'];
        $dmByPeer[$peerId] = $msg;
    }
}

$allPeerIds = array_values(array_unique(array_merge(array_keys($matchByPeer), array_keys($dmByPeer))));
if (empty($allPeerIds)) {
    sendSuccess(['incoming' => [], 'contacts' => []]);
}

$uIn = implode(',', array_fill(0, count($allPeerIds), '?'));
$uStmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
            u.level, u.study_time, u.study_style, u.streak, u.is_public,
            EXISTS(SELECT 1 FROM user_stories s WHERE s.user_id = u.id AND s.expires_at > UTC_TIMESTAMP()) AS has_story
     FROM users u WHERE u.id IN ($uIn)"
);
$uStmt->execute($allPeerIds);
$usersById = [];
foreach ($uStmt->fetchAll() as $u) {
    $u['is_public'] = (bool) ($u['is_public'] ?? 1);
    $usersById[$u['id']] = $u;
}

$mutedMap = dmMutedPeersMap($db, $uid);
$incoming = [];
$contacts = [];

foreach ($allPeerIds as $peerId) {
    $user = $usersById[$peerId] ?? null;
    if (!$user) continue;

    $hasStory = (bool) ($user['has_story'] ?? false);
    unset($user['has_story']);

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
