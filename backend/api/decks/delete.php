<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true);
$deckId = (int) ($input['deck_id'] ?? 0);

if (!$deckId) {
    sendError('deck_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM decks WHERE id = ? AND user_id = ?');
$stmt->execute([$deckId, $uid]);

if (!$stmt->fetch()) {
    sendError('Deck not found or not authorized', 403);
}

$db->prepare('DELETE FROM cards WHERE deck_id = ?')->execute([$deckId]);
$db->prepare('DELETE FROM decks WHERE id = ?')->execute([$deckId]);

sendSuccess([], 'Deck deleted');
