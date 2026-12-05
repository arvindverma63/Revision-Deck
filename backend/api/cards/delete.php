<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$cardId = (int) ($input['card_id'] ?? 0);

if (!$cardId) {
    sendError('card_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT c.deck_id FROM cards c JOIN decks d ON d.id = c.deck_id WHERE c.id = ? AND d.user_id = ?');
$stmt->execute([$cardId, $uid]);
$deckId = $stmt->fetchColumn();
if (!$deckId) {
    sendError('Card not found or not authorized', 403);
}

$db->prepare('DELETE FROM cards WHERE id = ?')->execute([$cardId]);
$db->prepare('UPDATE decks SET card_count = GREATEST(card_count - 1, 0) WHERE id = ?')->execute([$deckId]);

sendSuccess([], 'Card deleted');
