<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$viewerId = authenticate();
$targetId = trim((string) ($_GET['user_id'] ?? $viewerId));

if ($targetId === '') {
    sendError('user_id is required');
}

$db = getDB();
$stmt = $db->prepare(
    'SELECT id, name, avatar_url, exam, target_year, city, level, study_time, study_style, streak, is_public,
            (is_pro = 1 AND (pro_expires_at IS NULL OR pro_expires_at > UTC_TIMESTAMP())) AS is_pro
     FROM users WHERE id = ?'
);
$stmt->execute([$targetId]);
$user = $stmt->fetch();

if (!$user) {
    sendError('User not found', 404);
}

$aspirant = null;
try {
    $aStmt = $db->prepare(
        'SELECT branch, attempt, daily_hours, prep_stage, strong_subjects, weak_subjects, goal
         FROM aspirant_profiles WHERE user_id = ?'
    );
    $aStmt->execute([$targetId]);
    $row = $aStmt->fetch();
    if ($row) {
        $decode = fn($v) => is_string($v) && $v !== '' ? (json_decode($v, true) ?: []) : [];
        $aspirant = [
            'branch'          => $row['branch'] ?? '',
            'attempt'         => $row['attempt'] !== null ? (int) $row['attempt'] : null,
            'daily_hours'     => $row['daily_hours'] !== null ? (float) $row['daily_hours'] : null,
            'prep_stage'      => $row['prep_stage'] ?? '',
            'strong_subjects' => $decode($row['strong_subjects'] ?? ''),
            'weak_subjects'   => $decode($row['weak_subjects'] ?? ''),
            'goal'            => $row['goal'] ?? '',
        ];
    }
} catch (PDOException $e) {
    // Optional profile table.
}

$sStmt = $db->prepare(
    "SELECT s.id, s.image_url, s.caption,
            DATE_FORMAT(s.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            DATE_FORMAT(s.expires_at, '%Y-%m-%dT%H:%i:%sZ') AS expires_at,
            EXISTS(SELECT 1 FROM story_views v WHERE v.story_id = s.id AND v.viewer_id = ?) AS seen
     FROM user_stories s
     WHERE s.user_id = ? AND s.expires_at > UTC_TIMESTAMP()
     ORDER BY s.id ASC"
);
$sStmt->execute([$viewerId, $targetId]);
$stories = array_map(fn($s) => [
    'id'         => (int) $s['id'],
    'image_url'  => $s['image_url'],
    'caption'    => $s['caption'] ?: null,
    'created_at' => $s['created_at'],
    'expires_at' => $s['expires_at'],
    'seen'       => (bool) $s['seen'],
], $sStmt->fetchAll());

sendSuccess([
    'user'     => [
        'id'          => $user['id'],
        'name'        => $user['name'] ?: 'Student',
        'avatar_url'  => $user['avatar_url'] ?: null,
        'exam'        => $user['exam'] ?? '',
        'target_year' => $user['target_year'] !== null ? (int) $user['target_year'] : null,
        'city'        => $user['city'] ?: null,
        'level'       => $user['level'] ?? 'beginner',
        'study_time'  => $user['study_time'] ?: null,
        'study_style' => $user['study_style'] ?: null,
        'streak'      => (int) ($user['streak'] ?? 0),
        'is_public'   => (bool) ($user['is_public'] ?? 1),
        'is_pro'      => (bool) ($user['is_pro'] ?? 0),
    ],
    'aspirant' => $aspirant,
    'stories'  => $stories,
]);
