<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true);
$groupId  = (int) ($input['group_id'] ?? 0);
$message  = trim((string) ($input['message'] ?? ''));
$imageUrl = trim((string) ($input['image_url'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}
$mediaId  = (int) ($input['media_id'] ?? 0);

if ($message === '' && $imageUrl === '' && $mediaId <= 0) {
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
$media    = $mediaId > 0 ? requireOwnChatMedia($db, $mediaId, $uid) : null;
$msgType  = $media ? $media['kind'] : 'text';

// Optional reply: only to a message of the same group.
$replyToId = (int) ($input['reply_to_id'] ?? 0);
$replyTo   = null;
if ($replyToId > 0) {
    $replyTo = loadGroupReplyPreviews($db, $groupId, [$replyToId])[$replyToId] ?? null;
    if ($replyTo === null) $replyToId = 0;
}

$db->prepare(
    "INSERT INTO group_messages (group_id, user_id, user_name, message, msg_type, image_url, reply_to_id, media_id, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())"
)->execute([$groupId, $uid, $userName, $message, $msgType, $imageUrl !== '' ? $imageUrl : null, $replyToId > 0 ? $replyToId : null, $media ? $media['id'] : null]);

$msgId = (int) $db->lastInsertId();
setTyping($db, groupTypingKey($groupId), $uid, '', false);
$rowStmt = $db->prepare('SELECT ' . groupMessageSelectCols() . ' FROM group_messages WHERE id = ?');
$rowStmt->execute([$msgId]);
$avatars = loadUserAvatarsByIds($db, [$uid]);
$msg = formatGroupMessageRow(withChatMedia($db, [$rowStmt->fetch()])[0], null, $avatars[$uid] ?? null, $replyTo);

$fcmData = [
    'type'       => 'group_chat',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $msg['id'],
    'msg_type'   => $msgType,   // video/file messages are fetched by the app (the preview is too big for FCM)
    'user_id'    => $msg['user_id'],
    'user_name'  => $msg['user_name'],
    'message'    => $msg['message'],
    'image_url'  => $msg['image_url'] ?? '',
    'reply_to'   => $replyTo !== null ? json_encode($replyTo, JSON_UNESCAPED_UNICODE) : '',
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
    $notifBody = $msg['user_name'] . ': ' . ($media ? chatMediaLabel($media, $msg['message']) : ($msg['message'] !== '' ? $msg['message'] : 'Sent a photo'));
    foreach ($tokStmt->fetchAll(PDO::FETCH_COLUMN) as $tok) {
        fcmSendToken($tok, $fcmData, ['title' => $groupName, 'body' => $notifBody]);
    }
}

sendSuccess([
    'message'    => $msg,
    'fcm_pushed' => $fcmPushed,
], 'Message sent');
