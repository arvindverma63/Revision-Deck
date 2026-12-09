<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
$afterId = max(0, (int) ($_GET['after_id'] ?? 0));
$extraPollIdsRaw = trim((string) ($_GET['poll_ids'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$cols = groupMessageSelectCols();
if ($afterId > 0) {
    $stmt = $db->prepare("SELECT $cols FROM group_messages WHERE group_id = ? AND id > ? ORDER BY id ASC LIMIT 100");
    $stmt->execute([$groupId, $afterId]);
    $rows = $stmt->fetchAll();
} else {
    $stmt = $db->prepare(
        "SELECT * FROM (SELECT $cols FROM group_messages WHERE group_id = ? ORDER BY id DESC LIMIT 100) sub ORDER BY id ASC"
    );
    $stmt->execute([$groupId]);
    $rows = $stmt->fetchAll();
}

$msgPollIds = array_filter(array_map(fn($r) => (int) ($r['poll_id'] ?? 0), $rows));
$extraPollIds = $extraPollIdsRaw !== ''
    ? array_filter(array_map('intval', explode(',', $extraPollIdsRaw)), fn($v) => $v > 0)
    : [];
$pollsById = loadPollsByIds($db, array_merge($msgPollIds, $extraPollIds), $uid);
$avatarsById = loadUserAvatarsByIds($db, array_map(fn($r) => $r['user_id'] ?? '', $rows));
$repliesById = loadGroupReplyPreviews($db, $groupId, array_map(fn($r) => (int) ($r['reply_to_id'] ?? 0), $rows));

$messages = array_map(function ($r) use ($pollsById, $avatarsById, $repliesById) {
    $pid = (int) ($r['poll_id'] ?? 0);
    $rid = (int) ($r['reply_to_id'] ?? 0);
    return formatGroupMessageRow(
        $r,
        $pid > 0 ? ($pollsById[$pid] ?? null) : null,
        $avatarsById[$r['user_id']] ?? null,
        $rid > 0 ? ($repliesById[$rid] ?? null) : null
    );
}, $rows);

$updatedPolls = [];
foreach ($extraPollIds as $pid) {
    if (isset($pollsById[$pid]) && $pollsById[$pid]['group_id'] === $groupId) {
        $updatedPolls[] = $pollsById[$pid];
    }
}

sendSuccess([
    'messages'    => $messages,
    'polls'       => $updatedPolls,
    'fcm_topic'   => "group_$groupId",
    'fcm_enabled' => fcmConfigured(),
]);
