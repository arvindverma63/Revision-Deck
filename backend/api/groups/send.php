<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true);
$groupId  = (int) ($input['group_id'] ?? 0);
$message  = trim((string) ($input['message'] ?? ''));
$imageUrl = trim((string) ($input['image_url'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}
if ($message === '' && $imageUrl === '') {
    sendError('Message or image is required');
}
if (mb_strlen($message, 'UTF-8') > 2000) {
    sendError('Message is too long (max 2000 characters)');
}
if ($imageUrl !== '' && (!preg_match('#^https?://#i', $imageUrl) || mb_strlen($imageUrl, 'UTF-8') > 500)) {
    sendError('Invalid image_url');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);
$userName = resolveSenderName($db, $uid, (string) ($input['user_name'] ?? ''));

$db->prepare(
    "INSERT INTO group_messages (group_id, user_id, user_name, message, msg_type, image_url, created_at)
     VALUES (?, ?, ?, ?, 'text', ?, UTC_TIMESTAMP())"
)->execute([$groupId, $uid, $userName, $message, $imageUrl !== '' ? $imageUrl : null]);

$msgId = (int) $db->lastInsertId();
$rowStmt = $db->prepare('SELECT ' . groupMessageSelectCols() . ' FROM group_messages WHERE id = ?');
$rowStmt->execute([$msgId]);
$avatars = loadUserAvatarsByIds($db, [$uid]);
$msg = formatGroupMessageRow($rowStmt->fetch(), null, $avatars[$uid] ?? null);

$fcmData = [
    'type'       => 'group_chat',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $msg['id'],
    'msg_type'   => 'text',
    'user_id'    => $msg['user_id'],
    'user_name'  => $msg['user_name'],
    'message'    => $msg['message'],
    'image_url'  => $msg['image_url'] ?? '',
    'created_at' => $msg['created_at'],
];
$fcmPushed = fcmSendTopic("group_$groupId", $fcmData);

if (fcmConfigured()) {
    $gStmt = $db->prepare('SELECT name FROM study_groups WHERE id = ?');
    $gStmt->execute([$groupId]);
    $groupName = ($gStmt->fetchColumn() ?: 'Study group');
    $tokStmt = $db->prepare(
        "SELECT u.fcm_token FROM group_members gm
         JOIN users u ON u.id = gm.user_id
         WHERE gm.group_id = ? AND gm.user_id != ? AND u.fcm_token IS NOT NULL AND u.fcm_token != ''
         LIMIT 30"
    );
    $tokStmt->execute([$groupId, $uid]);
    $notifBody = $msg['user_name'] . ': ' . ($msg['message'] !== '' ? $msg['message'] : 'Sent a photo');
    foreach ($tokStmt->fetchAll(PDO::FETCH_COLUMN) as $tok) {
        fcmSendToken($tok, $fcmData, ['title' => $groupName, 'body' => $notifBody]);
    }
}

sendSuccess([
    'message'    => $msg,
    'fcm_pushed' => $fcmPushed,
], 'Message sent');
