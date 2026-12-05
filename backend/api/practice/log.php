<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$deckId = (int) ($input['deck_id'] ?? 0);
$total  = max(0, min(1000, (int) ($input['total'] ?? 0)));
$known  = max(0, min($total, (int) ($input['known'] ?? 0)));

if (!$deckId || $total === 0) {
    sendError('deck_id and total are required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM decks WHERE id = ? AND (user_id = ? OR is_public = 1)');
$stmt->execute([$deckId, $uid]);
if (!$stmt->fetch()) {
    sendError('Deck not found', 404);
}

$db->prepare(
    'INSERT INTO practice_sessions (user_id, deck_id, known, total, duration_sec, review_round, created_at)
     VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([
    $uid, $deckId, $known, $total,
    max(0, min(86400, (int) ($input['duration_sec'] ?? 0))),
    !empty($input['review_round']) ? 1 : 0,
]);
$sessionId = (int) $db->lastInsertId();

$db->prepare('UPDATE users SET last_active = NOW() WHERE id = ?')->execute([$uid]);

sendSuccess(['id' => $sessionId], 'Session saved');
