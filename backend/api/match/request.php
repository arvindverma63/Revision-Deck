<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);
$toUid = $input['matched_user_id'] ?? '';

if (empty($toUid)) {
    sendError('matched_user_id is required');
}

if ($toUid === $uid) {
    sendError('Cannot send request to yourself');
}

$db = getDB();

// Check target user exists
$stmt = $db->prepare('SELECT id FROM users WHERE id = ?');
$stmt->execute([$toUid]);
if (!$stmt->fetch()) {
    sendError('User not found', 404);
}

// Check no existing match record in either direction
$stmt = $db->prepare(
    'SELECT id, status FROM matches
     WHERE (user_id = ? AND matched_user_id = ?)
        OR (user_id = ? AND matched_user_id = ?)'
);
$stmt->execute([$uid, $toUid, $toUid, $uid]);
$existing = $stmt->fetch();

if ($existing) {
    sendError("A match record already exists (status: {$existing['status']})");
}

$db->prepare('INSERT INTO matches (user_id, matched_user_id, score, status) VALUES (?, ?, 0, ?)')
   ->execute([$uid, $toUid, 'pending']);

sendSuccess([], 'Connection request sent');
