<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$id    = (int) ($input['id'] ?? 0);

if (!$id || !array_key_exists('active', $input)) {
    sendError('id and active are required');
}

$stmt = getDB()->prepare('UPDATE deck_schedules SET active = ? WHERE id = ? AND user_id = ?');
$stmt->execute([$input['active'] ? 1 : 0, $id, $uid]);

sendSuccess([], $input['active'] ? 'Schedule resumed' : 'Schedule paused');
