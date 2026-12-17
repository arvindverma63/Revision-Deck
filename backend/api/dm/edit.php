<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?? [];
$messageId = (int) ($input['message_id'] ?? 0);
$message   = trim((string) ($input['message'] ?? ''));

if (!$messageId) {
    sendError('message_id is required');
}
if ($message === '') {
    sendError('Message cannot be empty');
}
if (mb_strlen($message, 'UTF-8') > 2000) {
    sendError('Message is too long (max 2000 characters)');
}

$db   = getDB();
$stmt = $db->prepare('SELECT * FROM direct_messages WHERE id = ?');
$stmt->execute([$messageId]);
$row = $stmt->fetch();

if (!$row) {
    sendError('Message not found', 404);
}
if (($row['sender_id'] ?? '') !== $uid) {
    sendError('Only the sender can edit this message', 403);
}
if (!empty($row['deleted_by_sender'])) {
    sendError('Cannot edit a deleted message', 400);
}

$db->prepare('UPDATE direct_messages SET message = ?, edited_at = UTC_TIMESTAMP() WHERE id = ? AND sender_id = ?')
   ->execute([$message, $messageId, $uid]);

$refetch = $db->prepare(
    'SELECT id, sender_id, receiver_id, message, image_url, reply_to_id, media_id, forwarded_from, edited_at, created_at FROM direct_messages WHERE id = ?'
);
$refetch->execute([$messageId]);
$updated = withChatMedia($db, [$refetch->fetch()])[0];

$userName = resolveSenderName($db, $uid, '');
$avatars  = loadUserAvatarsByIds($db, [$uid]);
$rid      = (int) ($updated['reply_to_id'] ?? 0);
$replyTo  = $rid > 0 ? (loadDmReplyPreviews($db, $uid, (string) $row['receiver_id'], [$rid])[$rid] ?? null) : null;
$msg      = formatDmMessageRow($updated, $userName, $avatars[$uid] ?? null, $replyTo);

$topic = dmFcmTopic($uid, (string) $row['receiver_id']);
fcmSendTopic($topic, [
    'type'        => 'direct_chat_edit',
    'dm_topic'    => $topic,
    'message_id'  => (string) $msg['id'],
    'sender_id'   => $msg['sender_id'],
    'receiver_id' => $msg['receiver_id'],
    'user_name'   => $msg['user_name'],
    'user_avatar' => $msg['user_avatar'] ?? '',
    'message'     => $msg['message'],
    'image_url'   => $msg['image_url'] ?? '',
    'edited'      => '1',
    'reply_to'    => $replyTo !== null ? json_encode($replyTo, JSON_UNESCAPED_UNICODE) : '',
    'created_at'  => $msg['created_at'],
]);

sendSuccess(['message' => $msg], 'Message updated');
