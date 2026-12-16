<?php
/**
 * WhatsApp-style "Message info" for one of my group messages: who has read it,
 * who has received it, and who hasn't yet.
 */
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid       = authenticate();
$messageId = (int) ($_GET['message_id'] ?? 0);
if ($messageId <= 0) {
    sendError('message_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT group_id, user_id FROM group_messages WHERE id = ?');
$stmt->execute([$messageId]);
$msg = $stmt->fetch();
if (!$msg) {
    sendError('Message not found', 404);
}
$groupId = (int) $msg['group_id'];
assertGroupMember($db, $groupId, $uid);
if ($msg['user_id'] !== $uid) {
    sendError('You can only see info for your own messages', 403);
}

sendSuccess(groupMessageInfo($db, $groupId, $messageId, $uid));
