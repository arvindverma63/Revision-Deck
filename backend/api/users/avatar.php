<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/imgbb.php';

$uid = authenticate();

if (empty($_FILES['image']) || !is_array($_FILES['image'])) {
    sendError('Image file is required');
}

$uploaded = uploadFileToImgbb($_FILES['image'], 'avatar');

$db = getDB();
$db->prepare('UPDATE users SET avatar_url = ? WHERE id = ?')
   ->execute([$uploaded['url'], $uid]);

sendSuccess(['avatar_url' => $uploaded['url']], 'Profile photo updated');
