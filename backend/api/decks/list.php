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

sendSuccess($stmt->fetchAll());
