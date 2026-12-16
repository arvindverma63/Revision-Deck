<?php
// POST /api/chat/upload (multipart): file, kind=video|file, name, duration_ms, width, height, thumb (base64 JPEG).
// Stores the file for 2 days and returns its media object; send it with media_id in groups/send or dm/send.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid = authenticate();
if (empty($_FILES['file']) || !is_array($_FILES['file'])) {
    // A body over PHP's post_max_size arrives with no $_FILES and no $_POST at all.
    if ((int) ($_SERVER['CONTENT_LENGTH'] ?? 0) > 0 && empty($_POST)) {
        sendError('File is too large (max ' . (CHAT_MEDIA_MAX_BYTES >> 20) . ' MB)', 413);
    }
    sendError('file is required');
}

$db    = getDB();
$media = saveChatMedia($db, $uid, $_FILES['file'], $_POST);

// Housekeeping without needing a cron job: about one upload in ten clears expired files.
if (random_int(1, 10) === 1) {
    cleanupExpiredChatMedia($db, 100);
}

sendSuccess(['media' => $media], 'Uploaded');
