<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$db    = getDB();

if (!empty($input['all'])) {
    $db->prepare('UPDATE notifications SET is_read = 1 WHERE user_id = ? AND is_read = 0')->execute([$uid]);
} elseif (!empty($input['id'])) {
    $db->prepare('UPDATE notifications SET is_read = 1 WHERE id = ? AND user_id = ?')->execute([(int) $input['id'], $uid]);
} else {
    sendError('Provide id or all');
}

sendSuccess([], 'Marked as read');
