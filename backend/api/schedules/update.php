<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$id    = (int) ($input['id'] ?? 0);

if (!$id) {
    sendError('id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM deck_schedules WHERE id = ? AND user_id = ?');
$stmt->execute([$id, $uid]);
if (!$stmt->fetch()) {
    sendError('Schedule not found', 404);
}

// Pause / resume only.
if (!array_key_exists('topic', $input)) {
    if (!array_key_exists('active', $input)) {
        sendError('Nothing to update');
    }
    $db->prepare('UPDATE deck_schedules SET active = ? WHERE id = ?')->execute([$input['active'] ? 1 : 0, $id]);
    sendSuccess([], $input['active'] ? 'Schedule resumed' : 'Schedule paused');
}

// Full edit.
$parsed = parseScheduleInput($input);
$f      = $parsed['fields'];
$db->prepare(
    'UPDATE deck_schedules SET topic = ?, exam = ?, notes = ?, quantity = ?, level = ?, language = ?,
            frequency = ?, local_time = ?, weekday = ?, next_run_at = ?, active = ?
     WHERE id = ?'
)->execute([$f['topic'], $f['exam'], $f['notes'], $f['quantity'], $f['level'], $f['language'],
            $f['frequency'], $f['local_time'], $f['weekday'], $parsed['next_run_at'],
            array_key_exists('active', $input) ? ($input['active'] ? 1 : 0) : 1, $id]);

sendSuccess(['next_run_at' => str_replace(' ', 'T', $parsed['next_run_at']) . 'Z'], 'Schedule updated');
