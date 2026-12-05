<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid  = authenticate();
$stmt = getDB()->prepare(
    "SELECT id, topic, exam, notes, quantity, level, language, frequency, local_time, weekday, active, last_deck_id,
            DATE_FORMAT(next_run_at, '%Y-%m-%dT%H:%i:%sZ') AS next_run_at,
            DATE_FORMAT(last_run_at, '%Y-%m-%dT%H:%i:%sZ') AS last_run_at
     FROM deck_schedules WHERE user_id = ? ORDER BY created_at DESC"
);
$stmt->execute([$uid]);

$rows = array_map(function ($r) {
    $r['active']   = (bool) $r['active'];
    $r['quantity'] = (int) $r['quantity'];
    $r['weekday']  = $r['weekday'] !== null ? (int) $r['weekday'] : null;
    return $r;
}, $stmt->fetchAll());

sendSuccess($rows);
