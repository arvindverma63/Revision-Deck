<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid         = authenticate();
$input       = json_decode(file_get_contents('php://input'), true) ?? [];
$messageId   = (int) ($input['message_id'] ?? 0);
$clearAll    = !empty($input['clear_all']);
$peerId      = trim((string) ($input['peer_id'] ?? ''));
$forEveryone = !empty($input['for_everyone']);

$db = getDB();

if ($clearAll) {
    if ($peerId === '' || $peerId === $uid) {
        sendError('Valid peer_id is required to clear chat');
    }
    $db->prepare('UPDATE direct_messages SET deleted_by_sender = 1 WHERE sender_id = ? AND receiver_id = ?')
       ->execute([$uid, $peerId]);
    $db->prepare('UPDATE direct_messages SET deleted_by_receiver = 1 WHERE receiver_id = ? AND sender_id = ?')
       ->execute([$uid, $peerId]);
    sendSuccess(['cleared' => true], 'Chat cleared for you');
}

// One message, or several (multi-select): message_ids must all be in chats I'm part of.
$ids = [];
foreach ((array) ($input['message_ids'] ?? [$messageId]) as $v) {
    $v = (int) $v;
    if ($v > 0) $ids[$v] = $v;
}
$ids = array_values($ids);
if (!$ids) {
    sendError('message_id is required');
}
if (count($ids) > 100) {
    sendError('You can delete up to 100 messages at a time');
}

$in   = implode(',', array_fill(0, count($ids), '?'));
$stmt = $db->prepare("SELECT id, sender_id, receiver_id, media_id FROM direct_messages WHERE id IN ($in)");
$stmt->execute($ids);
$rows = $stmt->fetchAll();

if (!$rows) {
    sendError('Message not found', 404);
}
foreach ($rows as $row) {
    if (($row['sender_id'] ?? '') !== $uid && ($row['receiver_id'] ?? '') !== $uid) {
        sendError('Not authorized for this message', 403);
    }
}
$found  = array_map(fn($r) => (int) $r['id'], $rows);
$single = count($found) === 1;

if ($forEveryone) {
    foreach ($rows as $row) {
        if (($row['sender_id'] ?? '') !== $uid) {
            sendError($single ? 'Only the sender can delete for everyone' : 'You can delete only your own messages for everyone', 403);
        }
    }
    $in2 = implode(',', array_fill(0, count($found), '?'));
    $db->prepare("DELETE FROM direct_messages WHERE sender_id = ? AND id IN ($in2)")->execute(array_merge([$uid], $found));
    $byTopic = [];
    foreach ($rows as $row) {
        $byTopic[dmFcmTopic((string) $row['sender_id'], (string) $row['receiver_id'])][] = (int) $row['id'];
        expireChatMediaIfUnused($db, (int) ($row['media_id'] ?? 0));
    }
    foreach ($byTopic as $topic => $topicIds) {
        fcmSendTopic($topic, [
            'type'        => 'direct_chat_delete',
            'dm_topic'    => $topic,
            'message_id'  => (string) $topicIds[0],
            'message_ids' => implode(',', $topicIds),
        ]);
    }
    sendSuccess(['deleted' => true, 'for_everyone' => true, 'message_id' => $found[0], 'message_ids' => $found],
        $single ? 'Deleted for everyone' : count($found) . ' messages deleted for everyone');
}

$in2 = implode(',', array_fill(0, count($found), '?'));
$db->prepare("UPDATE direct_messages SET deleted_by_sender = 1 WHERE sender_id = ? AND id IN ($in2)")
   ->execute(array_merge([$uid], $found));
$db->prepare("UPDATE direct_messages SET deleted_by_receiver = 1 WHERE receiver_id = ? AND id IN ($in2)")
   ->execute(array_merge([$uid], $found));

sendSuccess(['deleted' => true, 'for_everyone' => false, 'message_id' => $found[0], 'message_ids' => $found],
    $single ? 'Deleted for you' : count($found) . ' messages deleted for you');
