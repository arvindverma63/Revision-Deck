<?php
// POST /api/groups/delete {message_id | message_ids: [..], for_everyone}
//   for_everyone: the sender (or a group admin) removes them for all members.
//   otherwise: hidden only in my chat.
// Several messages (multi-select) must all be in one group; for everyone, every one must be allowed.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid         = authenticate();
$input       = json_decode(file_get_contents('php://input'), true) ?? [];
$forEveryone = !empty($input['for_everyone']);

$ids = [];
foreach ((array) ($input['message_ids'] ?? [$input['message_id'] ?? 0]) as $v) {
    $v = (int) $v;
    if ($v > 0) $ids[$v] = $v;
}
$ids = array_values($ids);
if (!$ids) sendError('message_id is required');
if (count($ids) > 100) sendError('You can delete up to 100 messages at a time');

$db = getDB();
$in = implode(',', array_fill(0, count($ids), '?'));
$st = $db->prepare("SELECT id, group_id, user_id, msg_type, media_id FROM group_messages WHERE id IN ($in)");
$st->execute($ids);
$rows = $st->fetchAll();
if (!$rows) sendError('Message not found', 404);
$groupIds = array_unique(array_map(fn($r) => (int) $r['group_id'], $rows));
if (count($groupIds) > 1) sendError('Messages must be from one group');
$groupId = (int) $groupIds[0];
assertGroupMember($db, $groupId, $uid);
$found = array_map(fn($r) => (int) $r['id'], $rows);

$single = count($found) === 1;
$reply = fn(bool $all, string $msg) => sendSuccess(
    ['deleted' => true, 'for_everyone' => $all, 'message_id' => $found[0], 'message_ids' => $found], $msg);

if (!$forEveryone) {
    $hide = $db->prepare('INSERT IGNORE INTO group_message_hides (user_id, message_id, group_id) VALUES (?, ?, ?)');
    foreach ($found as $id) $hide->execute([$uid, $id, $groupId]);
    $reply(false, $single ? 'Deleted for you' : count($found) . ' messages deleted for you');
}

$isAdmin = false;
try {
    $a = $db->prepare('SELECT creator_id FROM study_groups WHERE id = ?');
    $a->execute([$groupId]);
    $isAdmin = (string) $a->fetchColumn() === $uid;
} catch (Throwable $e) {
}
foreach ($rows as $row) {
    if ($row['user_id'] !== $uid && !$isAdmin) {
        sendError($single ? 'Only the sender can delete this for everyone' : 'You can delete only your own messages for everyone', 403);
    }
    if (in_array($row['msg_type'], ['poll', 'battle'], true)) sendError('Polls and battles cannot be deleted', 400);
}

$db->prepare("DELETE FROM group_messages WHERE id IN ($in)")->execute($ids);
$db->prepare("DELETE FROM message_reactions WHERE kind = 'group' AND message_id IN ($in)")->execute($ids);
try {
    $db->prepare("DELETE FROM group_message_hides WHERE message_id IN ($in)")->execute($ids);
} catch (Throwable $e) {
}
$dropped = false;
foreach ($rows as $row) {
    $mediaId = (int) ($row['media_id'] ?? 0);
    if ($mediaId > 0) {
        expireChatMediaIfUnused($db, $mediaId);
        $dropped = true;
    }
}
if ($dropped) cleanupExpiredChatMedia($db, 5);

fcmSendTopic("group_$groupId", [
    'type'        => 'group_chat_delete',
    'group_id'    => (string) $groupId,
    'message_id'  => (string) $found[0],
    'message_ids' => implode(',', $found),
]);

$reply(true, $single ? 'Deleted for everyone' : count($found) . ' messages deleted for everyone');
