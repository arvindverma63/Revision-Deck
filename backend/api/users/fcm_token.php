<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);
$token = trim((string) ($input['fcm_token'] ?? ''));

if ($token === '' || strlen($token) > 300) {
    sendError('Valid fcm_token is required');
}

$db = getDB();
$db->prepare('UPDATE users SET fcm_token = ? WHERE id = ?')->execute([$token, $uid]);

sendSuccess([], 'Device token updated');
