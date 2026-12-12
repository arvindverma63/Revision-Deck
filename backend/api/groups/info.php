<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$gStmt = $db->prepare(
    "SELECT g.id, g.name, g.exam, g.creator_id, g.avatar_url, g.invite_code, g.streak,
            DATE_FORMAT(g.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            (SELECT COUNT(*) FROM group_members WHERE group_id = g.id) AS member_count
     FROM study_groups g WHERE g.id = ?"
);
$gStmt->execute([$groupId]);
$group = $gStmt->fetch();
$inviteCode = ensureGroupInviteCode($db, $groupId, $group['invite_code'] ?? null);

$mStmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.level,
            u.study_time, u.study_style, u.streak,
            (u.is_pro = 1 AND (u.pro_expires_at IS NULL OR u.pro_expires_at > UTC_TIMESTAMP())) AS is_pro,
            DATE_FORMAT(gm.joined_at, '%Y-%m-%dT%H:%i:%sZ') AS joined_at,
            EXISTS(SELECT 1 FROM user_stories s WHERE s.user_id = u.id AND s.expires_at > UTC_TIMESTAMP()) AS has_story
     FROM group_members gm
     JOIN users u ON u.id = gm.user_id
     WHERE gm.group_id = ?
     ORDER BY (u.id = ?) DESC, gm.joined_at ASC"
);
$mStmt->execute([$groupId, $group['creator_id'] ?? '']);
$members = array_map(fn($m) => [
    'id'          => $m['id'],
    'name'        => $m['name'] ?: 'Student',
    'avatar_url'  => $m['avatar_url'] ?: null,
    'exam'        => $m['exam'] ?? '',
    'target_year' => $m['target_year'] !== null ? (int) $m['target_year'] : null,
    'city'        => $m['city'] ?: null,
    'level'       => $m['level'] ?? 'beginner',
    'study_time'  => $m['study_time'] ?: null,
    'study_style' => $m['study_style'] ?: null,
    'streak'      => (int) ($m['streak'] ?? 0),
    'is_creator'  => $m['id'] === ($group['creator_id'] ?? ''),
    'is_pro'      => (bool) $m['is_pro'],
    'has_story'   => (bool) $m['has_story'],
    'joined_at'   => $m['joined_at'],
], $mStmt->fetchAll());

// Shared media (images)
$mediaStmt = $db->prepare(
    "SELECT id, user_id, user_name, message, image_url,
            DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM group_messages
     WHERE group_id = ? AND image_url IS NOT NULL AND image_url != ''
     ORDER BY id DESC LIMIT 100"
);
$mediaStmt->execute([$groupId]);
$media = array_map(function ($r) {
    $imgUrl   = $r['image_url'];
    $thumbUrl = $imgUrl;
    $pos = strpos($imgUrl, '/backend/uploads/');
    if ($pos !== false) {
        $rel      = substr($imgUrl, $pos + strlen('/backend/uploads/'));
        $dot      = strrpos($rel, '.');
        $thumbRel = $dot !== false ? substr($rel, 0, $dot) . '_thumb' . substr($rel, $dot) : '';
        if ($thumbRel !== '' && is_file(__DIR__ . '/../../uploads/' . $thumbRel)) {
            $thumbUrl = substr($imgUrl, 0, $pos) . '/backend/uploads/' . $thumbRel;
        }
    }
    return [
        'message_id' => (int) $r['id'],
        'user_id'    => $r['user_id'],
        'user_name'  => $r['user_name'] ?: 'Student',
        'caption'    => $r['message'],
        'image_url'  => $imgUrl,
        'thumb_url'  => $thumbUrl,
        'created_at' => $r['created_at'],
    ];
}, $mediaStmt->fetchAll());

// Shared links extracted from text messages
$linkStmt = $db->prepare(
    "SELECT id, user_id, user_name, message,
            DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM group_messages
     WHERE group_id = ? AND msg_type = 'text'
       AND (message LIKE '%http://%' OR message LIKE '%https://%' OR message LIKE '%www.%')
     ORDER BY id DESC LIMIT 100"
);
$linkStmt->execute([$groupId]);
$links = [];
foreach ($linkStmt->fetchAll() as $r) {
    if (preg_match_all('/\b((?:https?:\/\/|www\.)[^\s<>"\'\)]+)/i', $r['message'], $matches)) {
        $urls = array_values(array_unique(array_map(function ($u) {
            return str_starts_with(strtolower($u), 'www.') ? "https://$u" : $u;
        }, $matches[1])));
        if (!empty($urls)) {
            $links[] = [
                'message_id' => (int) $r['id'],
                'user_id'    => $r['user_id'],
                'user_name'  => $r['user_name'] ?: 'Student',
                'message'    => $r['message'],
                'urls'       => $urls,
                'created_at' => $r['created_at'],
            ];
        }
    }
}

// Polls & Quizzes
$pollMsgStmt = $db->prepare(
    "SELECT id, user_id, user_name, poll_id, DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM group_messages
     WHERE group_id = ? AND poll_id IS NOT NULL
     ORDER BY id DESC LIMIT 50"
);
$pollMsgStmt->execute([$groupId]);
$pollMsgRows = $pollMsgStmt->fetchAll();
$pollIds = array_map(fn($r) => (int) $r['poll_id'], $pollMsgRows);
$pollsById = loadPollsByIds($db, $pollIds, $uid);
$polls = [];
foreach ($pollMsgRows as $r) {
    $pid = (int) $r['poll_id'];
    if (isset($pollsById[$pid])) {
        $polls[] = [
            'message_id' => (int) $r['id'],
            'user_name'  => $r['user_name'] ?: 'Student',
            'created_at' => $r['created_at'],
            'poll'       => $pollsById[$pid],
        ];
    }
}

[$maxMembers, , $creatorPro] = groupCapacity($db, $groupId);

sendSuccess([
    'group'   => [
        'id'           => (int) $group['id'],
        'name'         => $group['name'],
        'exam'         => $group['exam'] ?? '',
        'creator_id'   => $group['creator_id'] ?? '',
        'is_creator'   => ($group['creator_id'] ?? '') === $uid,
        'avatar_url'   => ($group['avatar_url'] ?? '') !== '' ? $group['avatar_url'] : null,
        'invite_code'  => $inviteCode,
        'invite_link'  => groupInviteUrl($inviteCode),
        'streak'       => (int) ($group['streak'] ?? 0),
        'member_count' => (int) ($group['member_count'] ?? count($members)),
        'max_members'  => $maxMembers,
        'creator_is_pro' => $creatorPro,
        'created_at'   => $group['created_at'],
    ],
    'members' => $members,
    'media'   => $media,
    'links'   => $links,
    'polls'   => $polls,
]);
