<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid     = authenticate();
$peerId  = trim((string) ($_GET['peer_id'] ?? ''));
$afterId = max(0, (int) ($_GET['after_id'] ?? 0));

if ($peerId === '' || $peerId === $uid) {
    sendError('Valid peer_id is required');
}

$db = getDB();
$uStmt = $db->prepare('SELECT id FROM users WHERE id = ?');
$uStmt->execute([$peerId]);
if (!$uStmt->fetch()) {
    sendError('User not found', 404);
}

$cols = 'id, sender_id, receiver_id, message, image_url, created_at';
if ($afterId > 0) {
    $stmt = $db->prepare(
        "SELECT $cols FROM direct_messages
         WHERE ((sender_id = ? AND receiver_id = ?) OR (sender_id = ? AND receiver_id = ?))
           AND id > ?
         ORDER BY id ASC LIMIT 100"
    );
    $stmt->execute([$uid, $peerId, $peerId, $uid, $afterId]);
    $rows = $stmt->fetchAll();
} else {
    $stmt = $db->prepare(
        "SELECT * FROM (
            SELECT $cols FROM direct_messages
            WHERE (sender_id = ? AND receiver_id = ?) OR (sender_id = ? AND receiver_id = ?)
            ORDER BY id DESC LIMIT 100
         ) sub ORDER BY id ASC"
    );
    $stmt->execute([$uid, $peerId, $peerId, $uid]);
    $rows = $stmt->fetchAll();
}

$namesById   = [];
$avatarsById = loadUserAvatarsByIds($db, [$uid, $peerId]);
$nameStmt    = $db->prepare('SELECT id, name FROM users WHERE id IN (?, ?)');
$nameStmt->execute([$uid, $peerId]);
foreach ($nameStmt->fetchAll() as $u) {
    $namesById[$u['id']] = $u['name'] ?: 'Student';
}

$messages = array_map(fn($r) => formatDmMessageRow(
    $r,
    $namesById[$r['sender_id']] ?? 'Student',
    $avatarsById[$r['sender_id']] ?? null
), $rows);

sendSuccess([
    'messages'    => $messages,
    'fcm_topic'   => dmFcmTopic($uid, $peerId),
    'fcm_enabled' => fcmConfigured(),
]);
