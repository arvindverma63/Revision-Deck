<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$peerId = trim((string) ($input['peer_id'] ?? ''));
$muted  = !empty($input['muted']);

if ($peerId === '' || $peerId === $uid) {
    sendError('Valid peer_id is required');
}

$db    = getDB();
$check = $db->prepare('SELECT id FROM users WHERE id = ?');
$check->execute([$peerId]);
if (!$check->fetch()) {
    sendError('User not found', 404);
}

$db->prepare(
    'INSERT INTO dm_chat_settings (user_id, peer_id, muted)
     VALUES (?, ?, ?)
     ON DUPLICATE KEY UPDATE muted = VALUES(muted)'
)->execute([$uid, $peerId, $muted ? 1 : 0]);

sendSuccess([
    'peer_id' => $peerId,
    'muted'   => $muted,
], $muted ? 'Notifications disabled for this chat' : 'Notifications enabled');
