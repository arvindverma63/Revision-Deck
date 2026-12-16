<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid = authenticate();
$db  = getDB();

$stmt = $db->prepare(
    "SELECT
        CASE WHEN dm.sender_id = ? THEN dm.receiver_id ELSE dm.sender_id END AS peer_id,
        MAX(dm.id) AS last_id
     FROM direct_messages dm
     WHERE (dm.sender_id = ? AND dm.deleted_by_sender = 0)
        OR (dm.receiver_id = ? AND dm.deleted_by_receiver = 0)
     GROUP BY peer_id
     ORDER BY last_id DESC
     LIMIT 30"
);
$stmt->execute([$uid, $uid, $uid]);
$pairs = $stmt->fetchAll();

if (empty($pairs)) {
    sendSuccess([]);
}

$lastIds = array_map(fn($p) => (int) $p['last_id'], $pairs);
$peerIds = array_map(fn($p) => $p['peer_id'], $pairs);

$mIn = implode(',', array_fill(0, count($lastIds), '?'));
$mStmt = $db->prepare("SELECT id, sender_id, receiver_id, message, image_url, media_id, DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at FROM direct_messages WHERE id IN ($mIn)");
$mStmt->execute($lastIds);
$msgsById = [];
foreach (withChatMedia($db, $mStmt->fetchAll()) as $m) {
    $msgsById[(int) $m['id']] = $m;
}

$uIn = implode(',', array_fill(0, count($peerIds), '?'));
$uStmt = $db->prepare("SELECT id, name, avatar_url, exam, target_year, city, level, study_time, study_style, streak FROM users WHERE id IN ($uIn)");
$uStmt->execute($peerIds);
$usersById = [];
foreach ($uStmt->fetchAll() as $u) {
    $usersById[$u['id']] = $u;
}

$mutedMap = dmMutedPeersMap($db, $uid);
$threads  = [];
foreach ($pairs as $p) {
    $peer = $usersById[$p['peer_id']] ?? null;
    $last = $msgsById[(int) $p['last_id']] ?? null;
    if (!$peer || !$last) continue;
    $threads[] = [
        'user'         => $peer,
        'last_message' => $last['media'] ? chatMediaLabel($last['media'], (string) $last['message'])
                                         : ($last['message'] ?: ($last['image_url'] ? 'Photo' : '')),
        'last_at'      => $last['created_at'],
        'last_from_me' => $last['sender_id'] === $uid,
        'is_muted'     => !empty($mutedMap[$p['peer_id']]),
    ];
}

sendSuccess($threads);
