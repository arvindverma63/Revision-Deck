<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/matching.php';

$uid   = authenticate();
$query = trim((string) ($_GET['q'] ?? ''));
$db    = getDB();
$me    = fetchMatchViewer($db, $uid);

if (!$me) {
    sendError('User profile not found. Complete onboarding first.', 404);
}

$params = [$uid, $uid, $uid, $uid, $uid];
$where  = "u.id != ? AND u.is_public = 1 AND u.name IS NOT NULL AND TRIM(u.name) != ''
           AND NOT EXISTS (
               SELECT 1 FROM matches mr
               WHERE mr.status = 'rejected'
                 AND ((mr.user_id = ? AND mr.matched_user_id = u.id)
                   OR (mr.matched_user_id = ? AND mr.user_id = u.id))
           )";
$params[] = $uid;
$params[] = $uid;

if ($query !== '') {
    $like     = '%' . $query . '%';
    $where   .= ' AND (u.name LIKE ? OR u.exam LIKE ? OR u.city LIKE ? OR COALESCE(ap.branch, \'\') LIKE ?)';
    $params[] = $like;
    $params[] = $like;
    $params[] = $like;
    $params[] = $like;
}

$stmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
            u.lat, u.lng, u.level, u.study_time, u.study_style, u.streak, u.is_public, u.last_active,
            (u.is_pro = 1 AND (u.pro_expires_at IS NULL OR u.pro_expires_at > UTC_TIMESTAMP())) AS is_pro,
            ap.branch AS aspirant_branch,
            (SELECT m.status FROM matches m
             WHERE (m.user_id = ? AND m.matched_user_id = u.id)
                OR (m.matched_user_id = ? AND m.user_id = u.id)
             ORDER BY m.id DESC LIMIT 1) AS match_status,
            (SELECT m.user_id FROM matches m
             WHERE (m.user_id = ? AND m.matched_user_id = u.id)
                OR (m.matched_user_id = ? AND m.user_id = u.id)
             ORDER BY m.id DESC LIMIT 1) AS match_initiator
     FROM users u
     LEFT JOIN aspirant_profiles ap ON ap.user_id = u.id
     WHERE $where AND u.blocked_at IS NULL
     ORDER BY u.last_active DESC
     LIMIT 60"
);
$stmt->execute($params);
$scored = formatScoredCandidates($me, $stmt->fetchAll(), $uid);

sendSuccess(array_slice($scored, 0, 40));
