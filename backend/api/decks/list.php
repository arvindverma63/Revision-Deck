<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid  = authenticate();
$db   = getDB();
$type = $_GET['type'] ?? 'mine';
$exam = $_GET['exam'] ?? '';

if ($type === 'public') {
    $sql    = 'SELECT d.*, u.name AS creator_name, b.name AS box_name FROM decks d JOIN users u ON d.user_id = u.id LEFT JOIN deck_boxes b ON b.id = d.box_id WHERE d.is_public = 1';
    $params = [];
    if ($exam) {
        $sql    .= ' AND d.exam = ?';
        $params[] = $exam;
    }
    $sql .= ' ORDER BY d.created_at DESC LIMIT 100';
} else {
    $sql    = 'SELECT d.*, b.name AS box_name FROM decks d LEFT JOIN deck_boxes b ON b.id = d.box_id WHERE d.user_id = ? ORDER BY d.created_at DESC';
    $params = [$uid];
}

$stmt = $db->prepare($sql);
$stmt->execute($params);
$decks = $stmt->fetchAll();

attachDeckPracticeStats($db, $decks, $uid);

sendSuccess($decks);
