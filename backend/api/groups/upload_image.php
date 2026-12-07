<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid     = authenticate();
$groupId = (int) ($_POST['group_id'] ?? 0);

if ($groupId <= 0) {
    sendError('group_id is required');
}

$apiKey = trim($_ENV['IMGBB_API_KEY'] ?? '');
if ($apiKey === '') {
    sendError('Image upload is not configured on the server', 503);
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);

if (empty($_FILES['image']) || !is_array($_FILES['image'])) {
    sendError('Image file is required');
}

$file = $_FILES['image'];
if (($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK) {
    sendError('Image upload failed (code ' . (int) ($file['error'] ?? -1) . ')');
}

$tmp  = $file['tmp_name'] ?? '';
$size = (int) ($file['size'] ?? 0);
if ($tmp === '' || !is_uploaded_file($tmp) || $size <= 0) {
    sendError('Invalid uploaded file');
}
if ($size > 5 * 1024 * 1024) {
    sendError('Image must be 5 MB or smaller');
}

$info = @getimagesize($tmp);
if (!$info || empty($info['mime'])) {
    sendError('File must be a valid image (JPEG, PNG, WebP or GIF)');
}
$allowedMimes = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
if (!in_array($info['mime'], $allowedMimes, true)) {
    sendError('Unsupported image format');
}

$ch = curl_init('https://api.imgbb.com/1/upload');
curl_setopt_array($ch, [
    CURLOPT_POST           => true,
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_CONNECTTIMEOUT => 10,
    CURLOPT_TIMEOUT        => 30,
    CURLOPT_POSTFIELDS     => [
        'key'   => $apiKey,
        'image' => new CURLFile($tmp, $info['mime'], basename($file['name'] ?? 'chat_image.jpg')),
    ],
]);
$resp    = curl_exec($ch);
$curlErr = curl_error($ch);
$code    = curl_getinfo($ch, CURLINFO_HTTP_CODE);
curl_close($ch);

if (!$resp) {
    sendError('Image host error: ' . ($curlErr ?: 'Empty response'), 422);
}

$json = json_decode($resp, true);
if ($code < 200 || $code >= 300 || empty($json['success']) || empty($json['data'])) {
    $msg = $json['error']['message'] ?? ($json['status_txt'] ?? 'ImgBB upload failed');
    sendError($msg, 422);
}

$data     = $json['data'];
$url      = $data['display_url'] ?? ($data['url'] ?? '');
$thumbUrl = $data['thumb']['url'] ?? $url;
if ($url === '') {
    sendError('ImgBB did not return an image URL', 422);
}

sendSuccess([
    'url'       => $url,
    'thumb_url' => $thumbUrl,
], 'Image uploaded');
