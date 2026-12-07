<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/imgbb.php';

$uid = authenticate();

if (empty($_FILES['image']) || !is_array($_FILES['image'])) {
    sendError('Story image is required');
}

$caption  = trim((string) ($_POST['caption'] ?? ''));
if (mb_strlen($caption, 'UTF-8') > 300) {
    $caption = mb_substr($caption, 0, 300);
}

$uploaded = uploadFileToImgbb($_FILES['image'], 'story');

$db = getDB();
$db->prepare(
    'INSERT INTO user_stories (user_id, image_url, caption, created_at, expires_at)
     VALUES (?, ?, ?, UTC_TIMESTAMP(), DATE_ADD(UTC_TIMESTAMP(), INTERVAL 24 HOUR))'
)->execute([$uid, $uploaded['url'], $caption !== '' ? $caption : null]);

$storyId = (int) $db->lastInsertId();
$stmt = $db->prepare(
    "SELECT id, image_url, caption,
            DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            DATE_FORMAT(expires_at, '%Y-%m-%dT%H:%i:%sZ') AS expires_at
     FROM user_stories WHERE id = ?"
);
$stmt->execute([$storyId]);
$row = $stmt->fetch();

sendSuccess([
    'id'          => (int) $row['id'],
    'image_url'   => $row['image_url'],
    'caption'     => $row['caption'] ?: null,
    'created_at'  => $row['created_at'],
    'expires_at'  => $row['expires_at'],
    'seen'        => true,
    'views_count' => 0,
], 'Story posted');
