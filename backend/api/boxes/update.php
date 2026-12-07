<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$boxId = (int) ($input['box_id'] ?? 0);
$name  = mb_substr(trim((string) ($input['name'] ?? '')), 0, 150);

if (!$boxId || $name === '') {
    sendError('box_id and name are required');
}

$db  = getDB();
$box = assertBoxOwner($db, $boxId, $uid);

$subject     = mb_substr(trim((string) ($input['subject'] ?? $box['subject'])), 0, 100);
$exam        = mb_substr(trim((string) ($input['exam'] ?? $box['exam'])), 0, 50);
$description = mb_substr(trim((string) ($input['description'] ?? $box['description'])), 0, 500);
$isPublic    = array_key_exists('is_public', $input) ? (!empty($input['is_public']) ? 1 : 0) : (int) $box['is_public'];
$shareCode   = !empty($input['rotate_code']) ? generateBoxShareCode() : ensureBoxShareCode($db, $boxId, $box['share_code'] ?? '');

$db->prepare(
    'UPDATE deck_boxes SET name = ?, subject = ?, exam = ?, description = ?, is_public = ?, share_code = ?
     WHERE id = ? AND user_id = ?'
)->execute([$name, $subject, $exam, $description, $isPublic, $shareCode, $boxId, $uid]);

$updated = fetchBoxRow($db, 'b.id = ?', $boxId);

sendSuccess(formatBoxRow($updated, $uid), 'Box updated');
