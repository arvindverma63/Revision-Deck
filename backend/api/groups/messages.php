<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
$afterId = max(0, (int) ($_GET['after_id'] ?? 0));

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$cols = "id, group_id, user_id, user_name, message, image_url, DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at";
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

sendSuccess([
    'messages'    => array_map('formatGroupMessageRow', $rows),
    'fcm_topic'   => "group_$groupId",
    'fcm_enabled' => fcmConfigured(),
]);
