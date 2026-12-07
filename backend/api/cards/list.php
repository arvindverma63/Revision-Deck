<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid     = authenticate();
$deckId  = (int) ($_GET['deck_id'] ?? 0);
$boxCode = parseBoxShareCode((string) ($_GET['box_code'] ?? ''));

if (!$deckId) {
    sendError('deck_id is required');
}

$db   = getDB();
$stmt = $db->prepare(
    'SELECT d.id, d.user_id, d.is_public, b.is_public AS box_is_public, b.share_code AS box_share_code
     FROM decks d
     LEFT JOIN deck_boxes b ON b.id = d.box_id
     WHERE d.id = ?'
);
$stmt->execute([$deckId]);
$deck = $stmt->fetch();

$canView = $deck && (
    ($deck['user_id'] ?? '') === $uid ||
    !empty($deck['is_public']) ||
    !empty($deck['box_is_public']) ||
    ($boxCode !== '' && !empty($deck['box_share_code']) && hash_equals((string) $deck['box_share_code'], $boxCode))
);

if (!$canView) {
    sendError('Deck not found', 404);
}

$stmt = $db->prepare('SELECT * FROM cards WHERE deck_id = ? ORDER BY created_at ASC');
$stmt->execute([$deckId]);

sendSuccess($stmt->fetchAll());
