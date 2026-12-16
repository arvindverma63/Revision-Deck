<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/chat_meta.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid          = authenticate();
$afterDmId    = max(0, (int) ($_GET['after_dm_id'] ?? 0));
$afterGroupId = max(0, (int) ($_GET['after_group_id'] ?? 0));
$initOnly     = ($_GET['init'] ?? '') === '1';

$db = getDB();

// The app polls this while it's open: that keeps "online / last seen" fresh and means
// everything sent to this user has reached the phone (grey double ticks for the senders).
touchLastSeen($db, $uid);
markDmsDelivered($db, $uid);
markGroupsDelivered($db, $uid);

// Latest IDs visible to this user
$latestDmStmt = $db->prepare(
    'SELECT COALESCE(MAX(dm.id), 0)
     FROM direct_messages dm
     LEFT JOIN dm_chat_settings cs ON cs.user_id = ? AND cs.peer_id = dm.sender_id
     WHERE dm.receiver_id = ? AND dm.deleted_by_receiver = 0 AND COALESCE(cs.muted, 0) = 0'
);
$latestDmStmt->execute([$uid, $uid]);
$latestDmId = (int) $latestDmStmt->fetchColumn();

$latestGrpStmt = $db->prepare(
    'SELECT COALESCE(MAX(gm.id), 0)
     FROM group_messages gm
     JOIN group_members mem ON mem.group_id = gm.group_id AND mem.user_id = ?
     WHERE gm.user_id != ?'
);
$latestGrpStmt->execute([$uid, $uid]);
$latestGroupMsgId = (int) $latestGrpStmt->fetchColumn();

$reqStmt = $db->prepare(
    "SELECT COUNT(*) FROM matches WHERE matched_user_id = ? AND status = 'pending'"
);
$reqStmt->execute([$uid]);
$incomingRequests = (int) $reqStmt->fetchColumn();

if ($initOnly) {
    sendSuccess([
        'latest_dm_id'        => $latestDmId,
        'latest_group_msg_id' => $latestGroupMsgId,
        'incoming_requests'   => $incomingRequests,
        'dms'                 => [],
        'group_messages'      => [],
    ]);
}

$dmRows = [];
if ($latestDmId > $afterDmId) {
    $dStmt = $db->prepare(
        "SELECT dm.id, dm.sender_id, dm.message, dm.image_url, dm.media_id,
                DATE_FORMAT(dm.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
                u.name AS sender_name, u.avatar_url AS sender_avatar, u.exam AS sender_exam, u.level AS sender_level
         FROM direct_messages dm
         JOIN users u ON u.id = dm.sender_id
         LEFT JOIN dm_chat_settings cs ON cs.user_id = ? AND cs.peer_id = dm.sender_id
         WHERE dm.receiver_id = ? AND dm.deleted_by_receiver = 0 AND COALESCE(cs.muted, 0) = 0 AND dm.id > ?
         ORDER BY dm.id ASC
         LIMIT 20"
    );
    $dStmt->execute([$uid, $uid, $afterDmId]);
    $dmRows = array_map(fn($r) => [
        'id'            => (int) $r['id'],
        'sender_id'     => $r['sender_id'],
        'sender_name'   => $r['sender_name'] ?: 'Student',
        'sender_avatar' => $r['sender_avatar'] ?: null,
        'sender_exam'   => $r['sender_exam'] ?? '',
        'sender_level'  => $r['sender_level'] ?? 'beginner',
        'message'       => $r['media'] ? chatMediaLabel($r['media'], (string) $r['message'])
                                       : ($r['message'] ?: ($r['image_url'] ? 'Sent a photo' : '')),
        'created_at'    => $r['created_at'],
    ], withChatMedia($db, $dStmt->fetchAll()));
}

$groupRows = [];
if ($latestGroupMsgId > $afterGroupId) {
    $gStmt = $db->prepare(
        "SELECT gm.id, gm.group_id, gm.user_id, gm.user_name, gm.message, gm.msg_type, gm.image_url, gm.media_id,
                DATE_FORMAT(gm.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
                g.name AS group_name, g.exam AS group_exam, g.creator_id AS group_creator_id,
                g.avatar_url AS group_avatar, g.invite_code AS group_invite_code, g.streak AS group_streak,
                (SELECT COUNT(*) FROM group_members WHERE group_id = g.id) AS group_member_count
         FROM group_messages gm
         JOIN group_members mem ON mem.group_id = gm.group_id AND mem.user_id = ?
         JOIN study_groups g ON g.id = gm.group_id
         WHERE gm.user_id != ? AND gm.id > ?
         ORDER BY gm.id ASC
         LIMIT 20"
    );
    $gStmt->execute([$uid, $uid, $afterGroupId]);
    $groupRows = array_map(function ($r) {
        $text = trim((string) ($r['message'] ?? ''));
        if (!empty($r['media'])) {
            $text = chatMediaLabel($r['media'], $text);
        } elseif ($text === '' && !empty($r['image_url'])) {
            $text = 'Sent a photo';
        } elseif (($r['msg_type'] ?? 'text') === 'quiz') {
            $text = 'Quiz: ' . $text;
        } elseif (($r['msg_type'] ?? 'text') === 'poll') {
            $text = 'Poll: ' . $text;
        }
        return [
            'id'                 => (int) $r['id'],
            'group_id'           => (int) $r['group_id'],
            'group_name'         => $r['group_name'] ?: 'Study group',
            'group_exam'         => $r['group_exam'] ?? '',
            'group_creator_id'   => $r['group_creator_id'] ?? '',
            'group_avatar'       => $r['group_avatar'] ?: null,
            'group_invite_code'  => $r['group_invite_code'] ?? '',
            'group_streak'       => (int) ($r['group_streak'] ?? 0),
            'group_member_count' => (int) ($r['group_member_count'] ?? 1),
            'user_id'            => $r['user_id'],
            'user_name'          => $r['user_name'] ?: 'Student',
            'message'            => $text,
            'created_at'         => $r['created_at'],
        ];
    }, withChatMedia($db, $gStmt->fetchAll()));
}

sendSuccess([
    'latest_dm_id'        => $latestDmId,
    'latest_group_msg_id' => $latestGroupMsgId,
    'incoming_requests'   => $incomingRequests,
    'dms'                 => $dmRows,
    'group_messages'      => $groupRows,
]);
