<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$storyId = (int) ($input['story_id'] ?? 0);

if ($storyId <= 0) {
    sendError('story_id is required');
}

$db = getDB();
$db->prepare(
    'INSERT IGNORE INTO story_views (story_id, viewer_id, viewed_at) VALUES (?, ?, UTC_TIMESTAMP())'
)->execute([$storyId, $uid]);

sendSuccess([], 'Marked viewed');
