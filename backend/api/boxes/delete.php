<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$boxId = (int) ($input['box_id'] ?? 0);

if (!$boxId) {
    sendError('box_id is required');
}

$db = getDB();
assertBoxOwner($db, $boxId, $uid);

$db->prepare('UPDATE decks SET box_id = NULL WHERE box_id = ? AND user_id = ?')->execute([$boxId, $uid]);
$db->prepare('DELETE FROM deck_boxes WHERE id = ? AND user_id = ?')->execute([$boxId, $uid]);

sendSuccess([], 'Box deleted');
