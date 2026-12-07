<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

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

$currentCount = assertDeckHasCardRoom($db, $deckId, 1);

$db->prepare('INSERT INTO cards (deck_id, question, answer, difficulty) VALUES (?, ?, ?, ?)')
   ->execute([$deckId, $question, $answer, $difficulty]);
$cardId = (int) $db->lastInsertId();

$newCount = $currentCount + 1;
$db->prepare('UPDATE decks SET card_count = ? WHERE id = ?')->execute([$newCount, $deckId]);

sendSuccess([
    'card_id'    => $cardId,
    'card_count' => $newCount,
    'max_cards'  => MAX_CARDS_PER_DECK,
], 'Card created');
