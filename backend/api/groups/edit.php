<?php
// POST /api/groups/edit {message_id, message} — the sender edits their own text message.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?? [];
$messageId = (int) ($input['message_id'] ?? 0);
$message   = trim((string) ($input['message'] ?? ''));

if ($messageId <= 0) sendError('message_id is required');
if ($message === '') sendError('Message cannot be empty');
if (mb_strlen($message, 'UTF-8') > 2000) sendError('Message is too long (max 2000 characters)');

$db = getDB();
$st = $db->prepare('SELECT * FROM group_messages WHERE id = ?');
$st->execute([$messageId]);
$row = $st->fetch();
if (!$row) sendError('Message not found', 404);
$groupId = (int) $row['group_id'];
assertGroupMember($db, $groupId, $uid);
if ($row['user_id'] !== $uid) sendError('Only the sender can edit this message', 403);
if (in_array($row['msg_type'] ?? 'text', ['poll', 'battle'], true)) {
    sendError('This message cannot be edited', 400);
}

$db->prepare('UPDATE group_messages SET message = ?, edited_at = UTC_TIMESTAMP() WHERE id = ? AND user_id = ?')
   ->execute([$message, $messageId, $uid]);

$re = $db->prepare('SELECT ' . groupMessageSelectCols() . ' FROM group_messages WHERE id = ?');
$re->execute([$messageId]);
$updated = withChatMedia($db, [$re->fetch()])[0];
$rid     = (int) ($updated['reply_to_id'] ?? 0);
$replyTo = $rid > 0 ? (loadGroupReplyPreviews($db, $groupId, [$rid])[$rid] ?? null) : null;
$avatars = loadUserAvatarsByIds($db, [$uid]);
$msg     = formatGroupMessageRow($updated, null, $avatars[$uid] ?? null, $replyTo);

fcmSendTopic("group_$groupId", [
    'type'       => 'group_chat_edit',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $messageId,
    'message'    => $msg['message'],
]);

sendSuccess(['message' => $msg], 'Message updated');
