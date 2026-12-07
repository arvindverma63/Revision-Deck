<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$groupId = (int) ($input['group_id'] ?? 0);
$message = trim((string) ($input['message'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}
if ($message === '') {
    sendError('Message cannot be empty');
}
if (mb_strlen($message, 'UTF-8') > 2000) {
    sendError('Message is too long (max 2000 characters)');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$userStmt = $db->prepare('SELECT name FROM users WHERE id = ?');
$userStmt->execute([$uid]);
$userName = trim((string) ($userStmt->fetchColumn() ?: ''));
if ($userName === '') {
    $userName = trim((string) ($input['user_name'] ?? '')) ?: 'Student';
}

$db->prepare(
    'INSERT INTO group_messages (group_id, user_id, user_name, message, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$groupId, $uid, $userName, $message]);

$msgId = (int) $db->lastInsertId();
$rowStmt = $db->prepare(
    "SELECT id, group_id, user_id, user_name, message, DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM group_messages WHERE id = ?"
);
$rowStmt->execute([$msgId]);
$msg = formatGroupMessageRow($rowStmt->fetch());

$fcmPushed = fcmSendTopic("group_$groupId", [
    'type'       => 'group_chat',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $msg['id'],
    'user_id'    => $msg['user_id'],
    'user_name'  => $msg['user_name'],
    'message'    => $msg['message'],
    'created_at' => $msg['created_at'],
]);

sendSuccess([
    'message'    => $msg,
    'fcm_pushed' => $fcmPushed,
], 'Message sent');
