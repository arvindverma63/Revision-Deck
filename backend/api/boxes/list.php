<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid     = authenticate();
$filter  = $_GET['filter'] ?? 'mine';
$exam    = trim((string) ($_GET['exam'] ?? ''));
$subject = trim((string) ($_GET['subject'] ?? ''));
$db      = getDB();

$where  = [];
$params = [];

if ($filter === 'mine') {
    $where[]  = 'b.user_id = ?';
    $params[] = $uid;
} else {
    $where[] = 'b.is_public = 1';
    if ($exam !== '') {
        $where[]  = 'b.exam = ?';
        $params[] = $exam;
    }
    if ($subject !== '') {
        $where[]  = 'b.subject = ?';
        $params[] = $subject;
    }
}

$whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';
$limitSql = $filter === 'mine' ? '' : 'LIMIT 50';

$stmt = $db->prepare(
    "SELECT b.*, COALESCE(u.name, '') AS creator_name,
            COUNT(d.id) AS deck_count,
            COALESCE(SUM(d.card_count), 0) AS total_cards
     FROM deck_boxes b
     LEFT JOIN users u ON u.id = b.user_id
     LEFT JOIN decks d ON d.box_id = b.id
     $whereSql
     GROUP BY b.id
     ORDER BY b.created_at DESC
     $limitSql"
);
$stmt->execute($params);
$rows = $stmt->fetchAll();

$boxes = array_map(fn($row) => formatBoxRow($row, $uid), $rows);
sendSuccess($boxes);
