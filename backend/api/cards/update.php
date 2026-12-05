<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true) ?? [];
$cardId   = (int) ($input['card_id'] ?? 0);
$question = trim((string) ($input['question'] ?? ''));
$answer   = trim((string) ($input['answer'] ?? ''));

if (!$cardId || $question === '' || $answer === '') {
    sendError('card_id, question and answer are required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT c.id FROM cards c JOIN decks d ON d.id = c.deck_id WHERE c.id = ? AND d.user_id = ?');
$stmt->execute([$cardId, $uid]);
if (!$stmt->fetch()) {
    sendError('Card not found or not authorized', 403);
}

$db->prepare('UPDATE cards SET question = ?, answer = ? WHERE id = ?')->execute([$question, $answer, $cardId]);

sendSuccess([], 'Card updated');
