<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid  = authenticate();
$stmt = getDB()->prepare('SELECT * FROM aspirant_profiles WHERE user_id = ?');
$stmt->execute([$uid]);
$row = $stmt->fetch();

if (!$row) {
    sendSuccess(null, 'No aspirant profile yet');
}

$row['strong_subjects'] = json_decode($row['strong_subjects'] ?? '[]', true) ?: [];
$row['weak_subjects']   = json_decode($row['weak_subjects'] ?? '[]', true) ?: [];
$row['attempt']         = (int) $row['attempt'];
$row['daily_hours']     = (float) $row['daily_hours'];
unset($row['user_id']);

sendSuccess($row);
