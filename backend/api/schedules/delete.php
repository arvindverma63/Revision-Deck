<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$id    = (int) ($input['id'] ?? 0);

if (!$id) {
    sendError('id is required');
}

getDB()->prepare('DELETE FROM deck_schedules WHERE id = ? AND user_id = ?')->execute([$id, $uid]);

sendSuccess([], 'Schedule deleted');
