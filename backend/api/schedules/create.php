<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$parsed = parseScheduleInput($input);

$db   = getDB();
$stmt = $db->prepare('SELECT COUNT(*) FROM deck_schedules WHERE user_id = ?');
$stmt->execute([$uid]);
$limit = isUserPro($db, $uid) ? 10 : FREE_SCHEDULE_LIMIT;
if ((int) $stmt->fetchColumn() >= $limit) {
    sendError("Free accounts can have up to $limit scheduled decks. Delete one to add another.");
}

$f = $parsed['fields'];
$db->prepare(
    'INSERT INTO deck_schedules (user_id, topic, exam, notes, quantity, level, language, frequency, local_time, weekday, next_run_at, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$uid, $f['topic'], $f['exam'], $f['notes'], $f['quantity'], $f['level'], $f['language'],
            $f['frequency'], $f['local_time'], $f['weekday'], $parsed['next_run_at']]);

sendSuccess([
    'id'          => (int) $db->lastInsertId(),
    'next_run_at' => str_replace(' ', 'T', $parsed['next_run_at']) . 'Z',
], 'Schedule created');
