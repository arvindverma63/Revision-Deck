<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];

$db    = getDB();
$boxId = resolveOwnedBoxId($db, $input['box_id'] ?? null, $uid);

$deckIds = [];
if (!empty($input['deck_id'])) {
    $deckIds[] = (int) $input['deck_id'];
}
if (is_array($input['deck_ids'] ?? null)) {
    foreach ($input['deck_ids'] as $id) {
        if ((int) $id > 0) $deckIds[] = (int) $id;
    }
}
$deckIds = array_values(array_unique(array_filter($deckIds, fn($id) => $id > 0)));

if (!$deckIds) {
    sendError('deck_id or deck_ids is required');
}

$placeholders = implode(',', array_fill(0, count($deckIds), '?'));
$check = $db->prepare("SELECT id FROM decks WHERE user_id = ? AND id IN ($placeholders)");
$check->execute(array_merge([$uid], $deckIds));
$ownedIds = array_map('intval', $check->fetchAll(PDO::FETCH_COLUMN));

if (count($ownedIds) !== count($deckIds)) {
    sendError('One or more decks not found or not authorized', 403);
}

$db->prepare("UPDATE decks SET box_id = ? WHERE user_id = ? AND id IN ($placeholders)")
   ->execute(array_merge([$boxId, $uid], $deckIds));

sendSuccess([
    'box_id'   => $boxId,
    'deck_ids' => $deckIds,
], $boxId ? 'Moved to box' : 'Removed from box');
