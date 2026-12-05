<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];

$topic     = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 200);
$notes     = mb_substr(trim((string) ($input['notes'] ?? '')), 0, 12000);
$exam      = mb_substr(trim((string) ($input['exam'] ?? '')), 0, 50);
$quantity  = max(5, min(30, (int) ($input['quantity'] ?? 10)));
$level     = in_array($input['level'] ?? '', DECK_LEVELS, true) ? $input['level'] : 'medium';
$frequency = ($input['frequency'] ?? '') === 'weekly' ? 'weekly' : 'daily';
$localTime = preg_match('/^\d{2}:\d{2}$/', (string) ($input['local_time'] ?? '')) ? $input['local_time'] : '19:00';
$weekday   = $frequency === 'weekly' ? max(1, min(7, (int) ($input['weekday'] ?? 1))) : null;

if ($topic === '') {
    sendError('Enter a topic for your scheduled deck');
}

try {
    $first = new DateTime((string) ($input['first_run_at'] ?? 'now'));
} catch (Exception $e) {
    sendError('first_run_at must be an ISO date-time');
}
$first->setTimezone(new DateTimeZone('UTC'));
$firstUtc = $first->format('Y-m-d H:i:s');
if ($first <= new DateTime('now', new DateTimeZone('UTC'))) {
    $firstUtc = nextRunAfterNow($firstUtc, $frequency);
}

$db   = getDB();
$stmt = $db->prepare('SELECT COUNT(*) FROM deck_schedules WHERE user_id = ?');
$stmt->execute([$uid]);
if ((int) $stmt->fetchColumn() >= 10) {
    sendError('You can have up to 10 scheduled decks. Delete one to add another.');
}

$db->prepare(
    'INSERT INTO deck_schedules (user_id, topic, exam, notes, quantity, level, frequency, local_time, weekday, next_run_at, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$uid, $topic, $exam, $notes, $quantity, $level, $frequency, $localTime, $weekday, $firstUtc]);

sendSuccess(['id' => (int) $db->lastInsertId(), 'next_run_at' => str_replace(' ', 'T', $firstUtc) . 'Z'], 'Schedule created');
