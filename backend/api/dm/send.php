<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true);
$peerId   = trim((string) ($input['peer_id'] ?? ''));
$message  = trim((string) ($input['message'] ?? ''));
$imageUrl = trim((string) ($input['image_url'] ?? ''));

if ($peerId === '' || $peerId === $uid) {
    sendError('Valid peer_id is required');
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
$pStmt = $db->prepare('SELECT id, fcm_token FROM users WHERE id = ?');
$pStmt->execute([$peerId]);
$peerRow = $pStmt->fetch();
if (!$peerRow) {
    sendError('User not found', 404);
}

$userName = resolveSenderName($db, $uid, (string) ($input['user_name'] ?? ''));
$media    = $mediaId > 0 ? requireOwnChatMedia($db, $mediaId, $uid) : null;

// Optional reply: only to a message of this same conversation.
$replyToId = (int) ($input['reply_to_id'] ?? 0);
$replyTo   = null;
if ($replyToId > 0) {
    $replyTo = loadDmReplyPreviews($db, $uid, $peerId, [$replyToId])[$replyToId] ?? null;
    if ($replyTo === null) $replyToId = 0;
}

$db->prepare(
    'INSERT INTO direct_messages (sender_id, receiver_id, message, image_url, reply_to_id, media_id, created_at)
     VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$uid, $peerId, $message, $imageUrl !== '' ? $imageUrl : null, $replyToId > 0 ? $replyToId : null, $media ? $media['id'] : null]);

$msgId   = (int) $db->lastInsertId();
setTyping($db, dmTypingKey($uid, $peerId), $uid, '', false);
$rowStmt = $db->prepare('SELECT id, sender_id, receiver_id, message, image_url, media_id, created_at FROM direct_messages WHERE id = ?');
$rowStmt->execute([$msgId]);
$avatars = loadUserAvatarsByIds($db, [$uid]);
$msg     = formatDmMessageRow(withChatMedia($db, [$rowStmt->fetch()])[0], $userName, $avatars[$uid] ?? null, $replyTo);

$topic = dmFcmTopic($uid, $peerId);
$fcmPayload = [
    'type'        => 'direct_chat',
    'dm_topic'    => $topic,
    'message_id'  => (string) $msg['id'],
    'sender_id'   => $msg['sender_id'],
    'receiver_id' => $msg['receiver_id'],
    'user_name'   => $msg['user_name'],
    'user_avatar' => $msg['user_avatar'] ?? '',
    'message'     => $msg['message'],
    'image_url'   => $msg['image_url'] ?? '',
    'msg_type'    => $media ? $media['kind'] : 'text',   // video/file: the app fetches the message
    'reply_to'    => $replyTo !== null ? json_encode($replyTo, JSON_UNESCAPED_UNICODE) : '',
    'created_at'  => $msg['created_at'],
];
$fcmPushed = fcmSendTopic($topic, $fcmPayload);
$peerToken = trim((string) ($peerRow['fcm_token'] ?? ''));
if ($peerToken !== '' && !isDmMuted($db, $peerId, $uid)) {
    $notifBody = $media ? chatMediaLabel($media, $msg['message']) : ($msg['message'] !== '' ? $msg['message'] : 'Sent a photo');
    if (fcmSendToken($peerToken, $fcmPayload, ['title' => $msg['user_name'], 'body' => $notifBody])) {
        $fcmPushed = true;
    }
}

sendSuccess([
    'message'    => $msg,
    'fcm_pushed' => $fcmPushed,
], 'Message sent');
