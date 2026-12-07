<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];

$name        = mb_substr(trim((string) ($input['name'] ?? '')), 0, 150);
$subject     = mb_substr(trim((string) ($input['subject'] ?? '')), 0, 100);
$exam        = mb_substr(trim((string) ($input['exam'] ?? '')), 0, 50);
$description = mb_substr(trim((string) ($input['description'] ?? '')), 0, 500);
$isPublic    = !empty($input['is_public']) ? 1 : 0;
$deckIdsRaw  = is_array($input['deck_ids'] ?? null) ? $input['deck_ids'] : [];

if ($name === '') {
    sendError('name is required');
}

$db   = getDB();
$code = generateBoxShareCode();

$stmt = $db->prepare(
    'INSERT INTO deck_boxes (user_id, name, subject, exam, description, is_public, share_code)
     VALUES (?, ?, ?, ?, ?, ?, ?)'
);
$stmt->execute([$uid, $name, $subject, $exam, $description, $isPublic, $code]);
$boxId = (int) $db->lastInsertId();

$deckIds = array_values(array_unique(array_filter(array_map('intval', $deckIdsRaw), fn($id) => $id > 0)));
if ($deckIds) {
    $placeholders = implode(',', array_fill(0, count($deckIds), '?'));
    $params = array_merge([$boxId, $uid], $deckIds);
    $db->prepare("UPDATE decks SET box_id = ? WHERE user_id = ? AND id IN ($placeholders)")->execute($params);
}

$box = fetchBoxRow($db, 'b.id = ?', $boxId);

sendSuccess(formatBoxRow($box, $uid), 'Box created');
