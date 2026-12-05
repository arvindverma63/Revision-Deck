<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid  = authenticate();
$db   = getDB();
$type = $_GET['type'] ?? 'mine';
$exam = $_GET['exam'] ?? '';

if ($type === 'public') {
    $sql    = 'SELECT d.*, u.name AS creator_name FROM decks d JOIN users u ON d.user_id = u.id WHERE d.is_public = 1';
    $params = [];
    if ($exam) {
        $sql    .= ' AND d.exam = ?';
        $params[] = $exam;
    }
    $sql .= ' ORDER BY d.created_at DESC LIMIT 100';
} else {
    $sql    = 'SELECT * FROM decks WHERE user_id = ? ORDER BY created_at DESC';
    $params = [$uid];
}

$stmt = $db->prepare($sql);
$stmt->execute($params);
$decks = $stmt->fetchAll();

// Attach the user's own practice stats per deck (table may not exist before migration 005).
try {
    $ps = $db->prepare(
        "SELECT deck_id, COUNT(*) AS sessions,
                DATE_FORMAT(MAX(created_at), '%Y-%m-%dT%H:%i:%sZ') AS last_practiced_at,
                SUBSTRING_INDEX(GROUP_CONCAT(ROUND(known * 100 / NULLIF(total, 0)) ORDER BY created_at DESC), ',', 1) AS last_score
         FROM practice_sessions WHERE user_id = ? GROUP BY deck_id"
    );
    $ps->execute([$uid]);
    $stats = [];
    foreach ($ps->fetchAll() as $r) $stats[(int) $r['deck_id']] = $r;
    foreach ($decks as &$d) {
        $st = $stats[(int) $d['id']] ?? null;
        $d['sessions']          = $st ? (int) $st['sessions'] : 0;
        $d['last_practiced_at'] = $st['last_practiced_at'] ?? null;
        $d['last_score']        = $st && $st['last_score'] !== null ? (int) $st['last_score'] : null;
    }
    unset($d);
} catch (PDOException $e) {
}

sendSuccess($decks);
