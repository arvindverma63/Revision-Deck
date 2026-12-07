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
$stmt = $db->prepare('DELETE FROM user_stories WHERE id = ? AND user_id = ?');
$stmt->execute([$storyId, $uid]);
if ($stmt->rowCount() === 0) {
    sendError('Story not found', 404);
}
$db->prepare('DELETE FROM story_views WHERE story_id = ?')->execute([$storyId]);

sendSuccess([], 'Story deleted');
