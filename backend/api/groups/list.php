<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid = authenticate();
$db  = getDB();

$stmt = $db->prepare(
    'SELECT g.*, COUNT(gm2.user_id) AS member_count
     FROM study_groups g
     JOIN group_members gm  ON gm.group_id  = g.id AND gm.user_id = ?
     JOIN group_members gm2 ON gm2.group_id = g.id
     GROUP BY g.id
     ORDER BY g.created_at DESC'
);
$stmt->execute([$uid]);

sendSuccess($stmt->fetchAll());
