<?php
// POST /api/groups/delete {message_id, for_everyone}
//   for_everyone: the sender (or a group admin) removes it for all members.
//   otherwise: hidden only in my chat.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid         = authenticate();
$input       = json_decode(file_get_contents('php://input'), true) ?? [];
$messageId   = (int) ($input['message_id'] ?? 0);
$forEveryone = !empty($input['for_everyone']);

if ($messageId <= 0) sendError('message_id is required');

$db = getDB();
$st = $db->prepare('SELECT id, group_id, user_id, msg_type, media_id FROM group_messages WHERE id = ?');
$st->execute([$messageId]);
$row = $st->fetch();
if (!$row) sendError('Message not found', 404);
$groupId = (int) $row['group_id'];
assertGroupMember($db, $groupId, $uid);

if (!$forEveryone) {
    $db->prepare('INSERT IGNORE INTO group_message_hides (user_id, message_id, group_id) VALUES (?, ?, ?)')
       ->execute([$uid, $messageId, $groupId]);
    sendSuccess(['deleted' => true, 'for_everyone' => false, 'message_id' => $messageId], 'Deleted for you');
}

$isAdmin = false;
try {
    $a = $db->prepare('SELECT creator_id FROM study_groups WHERE id = ?');
    $a->execute([$groupId]);
    $isAdmin = (string) $a->fetchColumn() === $uid;
} catch (Throwable $e) {
}
if ($row['user_id'] !== $uid && !$isAdmin) sendError('Only the sender can delete this for everyone', 403);
if (in_array($row['msg_type'], ['poll', 'battle'], true)) sendError('Polls and battles cannot be deleted', 400);

$db->prepare('DELETE FROM group_messages WHERE id = ?')->execute([$messageId]);
$db->prepare("DELETE FROM message_reactions WHERE kind = 'group' AND message_id = ?")->execute([$messageId]);
try {
    $db->prepare('DELETE FROM group_message_hides WHERE message_id = ?')->execute([$messageId]);
} catch (Throwable $e) {
}
$mediaId = (int) ($row['media_id'] ?? 0);
if ($mediaId > 0) {
    $db->prepare('UPDATE chat_media SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 SECOND WHERE id = ?')->execute([$mediaId]);
    cleanupExpiredChatMedia($db, 5);
}

fcmSendTopic("group_$groupId", [
    'type'       => 'group_chat_delete',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $messageId,
]);

sendSuccess(['deleted' => true, 'for_everyone' => true, 'message_id' => $messageId], 'Deleted for everyone');
