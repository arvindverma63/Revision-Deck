<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid = authenticate();
$db  = getDB();
$stmt = $db->prepare(
    'SELECT id, name, avatar_url, phone, email, exam, target_year, city, area, level, study_time, study_style, streak, is_public, is_pro
     FROM users WHERE id = ?'
);
$stmt->execute([$uid]);
$user = $stmt->fetch();

if (!$user) {
    sendError('User profile not found', 404);
}

$user['is_public'] = (bool) ($user['is_public'] ?? 1);
$user['ai_quota']  = getAiQuotaStatus($db, $uid);
$user['is_pro']    = $user['ai_quota']['is_pro']; // expired plans read as free
sendSuccess($user);
