<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid       = authenticate();
$boxId     = (int) ($_GET['box_id'] ?? 0);
$shareRaw  = (string) ($_GET['share_code'] ?? $_GET['code'] ?? '');
$shareCode = parseBoxShareCode($shareRaw);

if (!$boxId && $shareCode === '') {
    sendError('box_id or share_code is required');
}

$db  = getDB();
$box = $boxId
    ? fetchBoxRow($db, 'b.id = ?', $boxId)
    : fetchBoxRow($db, 'b.share_code = ?', $shareCode);

if (!$box) {
    sendError('Box not found', 404);
}

$isOwner     = ($box['user_id'] ?? '') === $uid;
$isPublic    = !empty($box['is_public']);
$hasValidKey = $shareCode !== '' && hash_equals((string) ($box['share_code'] ?? ''), $shareCode);

if (!$isOwner && !$isPublic && !$hasValidKey) {
    sendError('This box is private. Ask the owner for its share link or make it public.', 403);
}

$deckStmt = $db->prepare(
    "SELECT d.*, COALESCE(u.name, '') AS creator_name, b.name AS box_name
     FROM decks d
     LEFT JOIN users u ON u.id = d.user_id
     LEFT JOIN deck_boxes b ON b.id = d.box_id
     WHERE d.box_id = ?
     ORDER BY d.created_at DESC"
);
$deckStmt->execute([(int) $box['id']]);
$decks = $deckStmt->fetchAll();
attachDeckPracticeStats($db, $decks, $uid);

sendSuccess([
    'box'   => formatBoxRow($box, $uid),
    'decks' => $decks,
]);
