<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$deckId = (int) ($input['deck_id'] ?? 0);
$title  = mb_substr(trim((string) ($input['title'] ?? '')), 0, 200);

if (!$deckId || $title === '') {
    sendError('deck_id and title are required');
}

$db    = getDB();
$check = $db->prepare('SELECT id, box_id FROM decks WHERE id = ? AND user_id = ?');
$check->execute([$deckId, $uid]);
$existing = $check->fetch();
if (!$existing) {
    sendError('Deck not found or not authorized', 403);
}

$boxId = array_key_exists('box_id', $input)
    ? resolveOwnedBoxId($db, $input['box_id'], $uid)
    : ($existing['box_id'] !== null ? (int) $existing['box_id'] : null);

$stmt = $db->prepare('UPDATE decks SET title = ?, exam = ?, subject = ?, is_public = ?, box_id = ? WHERE id = ? AND user_id = ?');
$stmt->execute([
    $title,
    mb_substr(trim((string) ($input['exam'] ?? '')), 0, 50),
    mb_substr(trim((string) ($input['subject'] ?? '')), 0, 100),
    !empty($input['is_public']) ? 1 : 0,
    $boxId,
    $deckId,
    $uid,
]);

sendSuccess(['box_id' => $boxId], 'Deck updated');
