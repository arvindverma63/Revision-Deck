<?php
/**
 * React to a group or direct message, WhatsApp-style: one reaction per person per message.
 * Body: {kind: 'group'|'dm', message_id, emoji}. Same emoji again, or an empty emoji, removes it.
 */
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?: [];
$kind      = ($input['kind'] ?? '') === 'dm' ? 'dm' : (($input['kind'] ?? '') === 'group' ? 'group' : '');
$messageId = (int) ($input['message_id'] ?? 0);
$emoji     = trim((string) ($input['emoji'] ?? ''));

if ($kind === '' || $messageId <= 0) {
    sendError('kind and message_id are required');
}
if ($emoji !== '' && !isValidReactionEmoji($emoji)) {
    sendError('Please pick an emoji');
}

$db = getDB();

// Access: a group member, or one side of the DM who can still see the message.
if ($kind === 'group') {
    $stmt = $db->prepare('SELECT group_id FROM group_messages WHERE id = ?');
    $stmt->execute([$messageId]);
    $groupId = (int) ($stmt->fetchColumn() ?: 0);
    if ($groupId <= 0) sendError('Message not found', 404);
    assertGroupMember($db, $groupId, $uid);
    $topic = "group_$groupId";
} else {
    $stmt = $db->prepare(
        'SELECT sender_id, receiver_id FROM direct_messages
         WHERE id = ? AND ((sender_id = ? AND deleted_by_sender = 0) OR (receiver_id = ? AND deleted_by_receiver = 0))'
    );
    $stmt->execute([$messageId, $uid, $uid]);
    $dm = $stmt->fetch();
    if (!$dm) sendError('Message not found', 404);
    $peerId = $dm['sender_id'] === $uid ? $dm['receiver_id'] : $dm['sender_id'];
    $topic  = dmFcmTopic($uid, $peerId);
}

$cur = $db->prepare('SELECT emoji FROM message_reactions WHERE kind = ? AND message_id = ? AND user_id = ?');
$cur->execute([$kind, $messageId, $uid]);
$existing = $cur->fetchColumn();

if ($emoji === '' || $existing === $emoji) {
    $db->prepare('DELETE FROM message_reactions WHERE kind = ? AND message_id = ? AND user_id = ?')
       ->execute([$kind, $messageId, $uid]);
    $myEmoji = null;
} else {
    $db->prepare(
        'INSERT INTO message_reactions (kind, message_id, user_id, emoji, created_at)
         VALUES (?, ?, ?, ?, UTC_TIMESTAMP())
         ON DUPLICATE KEY UPDATE emoji = VALUES(emoji), created_at = UTC_TIMESTAMP()'
    )->execute([$kind, $messageId, $uid, $emoji]);
    $myEmoji = $emoji;
}

// Tell the open chats to refresh this message's reactions.
$event = ['type' => 'chat_reaction', 'kind' => $kind, 'message_id' => (string) $messageId, 'user_id' => $uid];
if ($kind === 'group') {
    $event['group_id'] = (string) $groupId;
} else {
    $event['dm_topic'] = $topic;
}
fcmSendTopic($topic, $event);

sendSuccess([
    'message_id' => $messageId,
    'my_emoji'   => $myEmoji,
    'reactions'  => loadReactions($db, $kind, [$messageId], $uid)[$messageId] ?? [],
]);
