<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/imgbb.php';

$uid     = authenticate();
$groupId = (int) ($_POST['group_id'] ?? 0);

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

if (empty($_FILES['image']) || !is_array($_FILES['image'])) {
    sendError('Image file is required');
}

$uploaded = uploadFileToImgbb($_FILES['image'], 'chat');
sendSuccess($uploaded, 'Image uploaded');
