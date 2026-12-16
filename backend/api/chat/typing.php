<?php
// POST /api/chat/typing {kind:"dm"|"group", peer_id|group_id, typing:bool}
// The app sends this every few seconds while the person types, and typing:false when they stop or send.
// Others see it instantly through push (when set up) and in the next message poll otherwise.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$kind   = ($input['kind'] ?? '') === 'group' ? 'group' : 'dm';
$typing = !empty($input['typing']);
$db     = getDB();
$name   = resolveSenderName($db, $uid, '');
touchLastSeen($db, $uid);

if ($kind === 'group') {
    $groupId = (int) ($input['group_id'] ?? 0);
    if ($groupId <= 0) sendError('group_id is required');
    assertGroupMember($db, $groupId, $uid);
    setTyping($db, groupTypingKey($groupId), $uid, $name, $typing);
    fcmSendTopic("group_$groupId", [
        'type'      => 'chat_typing',
        'group_id'  => (string) $groupId,
        'user_id'   => $uid,
        'user_name' => $name,
        'typing'    => $typing ? '1' : '0',
    ]);
} else {
    $peerId = trim((string) ($input['peer_id'] ?? ''));
    if ($peerId === '' || $peerId === $uid) sendError('Valid peer_id is required');
    setTyping($db, dmTypingKey($uid, $peerId), $uid, $name, $typing);
    $topic = dmFcmTopic($uid, $peerId);
    fcmSendTopic($topic, [
        'type'      => 'chat_typing',
        'dm_topic'  => $topic,
        'user_id'   => $uid,
        'user_name' => $name,
        'typing'    => $typing ? '1' : '0',
    ]);
}

sendSuccess(['typing' => $typing]);
