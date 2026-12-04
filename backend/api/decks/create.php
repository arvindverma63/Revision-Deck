<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);

$title    = trim($input['title'] ?? '');
$exam     = $input['exam'] ?? '';
$subject  = $input['subject'] ?? '';
$isPublic = (int) ($input['is_public'] ?? 0);

if (empty($title)) {
    sendError('title is required');
}

$db   = getDB();
$stmt = $db->prepare(
    'INSERT INTO decks (user_id, title, exam, subject, is_public) VALUES (?, ?, ?, ?, ?)'
);
$stmt->execute([$uid, $title, $exam, $subject, $isPublic]);

sendSuccess(['deck_id' => (int) $db->lastInsertId()], 'Deck created');
