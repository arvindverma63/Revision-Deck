<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);

$deckId     = (int) ($input['deck_id'] ?? 0);
$question   = trim($input['question'] ?? '');
$answer     = trim($input['answer'] ?? '');
$difficulty = in_array($input['difficulty'] ?? '', ['easy', 'medium', 'hard'])
    ? $input['difficulty']
    : 'medium';

if (!$deckId || empty($question) || empty($answer)) {
    sendError('deck_id, question, and answer are required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM decks WHERE id = ? AND user_id = ?');
$stmt->execute([$deckId, $uid]);
if (!$stmt->fetch()) {
    sendError('Deck not found or not authorized', 403);
}

$db->prepare('INSERT INTO cards (deck_id, question, answer, difficulty) VALUES (?, ?, ?, ?)')
   ->execute([$deckId, $question, $answer, $difficulty]);

$db->prepare('UPDATE decks SET card_count = card_count + 1 WHERE id = ?')->execute([$deckId]);

sendSuccess(['card_id' => (int) $db->lastInsertId()], 'Card created');
