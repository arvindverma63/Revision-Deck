<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$deckId = (int) ($_GET['deck_id'] ?? 0);

if (!$deckId) {
    sendError('deck_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM decks WHERE id = ? AND (user_id = ? OR is_public = 1)');
$stmt->execute([$deckId, $uid]);
if (!$stmt->fetch()) {
    sendError('Deck not found', 404);
}

$stmt = $db->prepare('SELECT * FROM cards WHERE deck_id = ? ORDER BY created_at ASC');
$stmt->execute([$deckId]);

sendSuccess($stmt->fetchAll());
