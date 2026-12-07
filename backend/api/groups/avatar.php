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
assertGroupCreator($db, $groupId, $uid);

if (empty($_FILES['image']) || !is_array($_FILES['image'])) {
    sendError('Image file is required');
}

$uploaded = uploadFileToImgbb($_FILES['image'], 'avatar');

$db->prepare('UPDATE study_groups SET avatar_url = ? WHERE id = ?')
   ->execute([$uploaded['url'], $groupId]);

sendSuccess(['avatar_url' => $uploaded['url']], 'Group photo updated');
