<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid         = authenticate();
$input       = json_decode(file_get_contents('php://input'), true) ?? [];
$messageId   = (int) ($input['message_id'] ?? 0);
$clearAll    = !empty($input['clear_all']);
$peerId      = trim((string) ($input['peer_id'] ?? ''));
$forEveryone = !empty($input['for_everyone']);

$db = getDB();

if ($clearAll) {
    if ($peerId === '' || $peerId === $uid) {
        sendError('Valid peer_id is required to clear chat');
    }
    $db->prepare('UPDATE direct_messages SET deleted_by_sender = 1 WHERE sender_id = ? AND receiver_id = ?')
       ->execute([$uid, $peerId]);
    $db->prepare('UPDATE direct_messages SET deleted_by_receiver = 1 WHERE receiver_id = ? AND sender_id = ?')
       ->execute([$uid, $peerId]);
    sendSuccess(['cleared' => true], 'Chat cleared for you');
}

if (!$messageId) {
    sendError('message_id is required');
}

$stmt = $db->prepare('SELECT * FROM direct_messages WHERE id = ?');
$stmt->execute([$messageId]);
$row = $stmt->fetch();

if (!$row) {
    sendError('Message not found', 404);
}

$isSender   = ($row['sender_id'] ?? '') === $uid;
$isReceiver = ($row['receiver_id'] ?? '') === $uid;
if (!$isSender && !$isReceiver) {
    sendError('Not authorized for this message', 403);
}

if ($forEveryone) {
    if (!$isSender) {
        sendError('Only the sender can delete for everyone', 403);
    }
    $db->prepare('DELETE FROM direct_messages WHERE id = ? AND sender_id = ?')->execute([$messageId, $uid]);
    $topic = dmFcmTopic((string) $row['sender_id'], (string) $row['receiver_id']);
    fcmSendTopic($topic, [
        'type'       => 'direct_chat_delete',
        'dm_topic'   => $topic,
        'message_id' => (string) $messageId,
    ]);
    sendSuccess(['deleted' => true, 'for_everyone' => true, 'message_id' => $messageId], 'Deleted for everyone');
}

if ($isSender) {
    $db->prepare('UPDATE direct_messages SET deleted_by_sender = 1 WHERE id = ?')->execute([$messageId]);
} else {
    $db->prepare('UPDATE direct_messages SET deleted_by_receiver = 1 WHERE id = ?')->execute([$messageId]);
}

sendSuccess(['deleted' => true, 'for_everyone' => false, 'message_id' => $messageId], 'Deleted for you');
