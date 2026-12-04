<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid = authenticate();
$db  = getDB();

$stmt = $db->prepare('SELECT * FROM users WHERE id = ?');
$stmt->execute([$uid]);
$me = $stmt->fetch();

if (!$me) {
    sendError('User profile not found. Complete onboarding first.', 404);
}

// Candidates: same exam, not self, not already matched either direction
$stmt = $db->prepare(
    'SELECT u.* FROM users u
     WHERE u.id != ?
       AND u.exam = ?
       AND u.id NOT IN (
           SELECT matched_user_id FROM matches WHERE user_id = ?
           UNION
           SELECT user_id FROM matches WHERE matched_user_id = ?
       )
     ORDER BY u.last_active DESC
     LIMIT 50'
);
$stmt->execute([$uid, $me['exam'], $uid, $uid]);
$candidates = $stmt->fetchAll();

function matchScore(array $me, array $other): int {
    $score = 40; // base: same exam (pre-filtered)

    // Location: exact lat/lng distance, fallback to city match
    if (!empty($me['lat']) && !empty($other['lat'])) {
        $km = sqrt(
            pow(($me['lat'] - $other['lat']) * 111, 2) +
            pow(($me['lng'] - $other['lng']) * 111 * cos(deg2rad($me['lat'])), 2)
        );
        $score += $km <= 10 ? 25 : ($km <= 30 ? 10 : 0);
    } elseif (!empty($me['city']) && $me['city'] === $other['city']) {
        $score += 15;
    }

    if (!empty($me['target_year']) && $me['target_year'] === $other['target_year']) $score += 15;
    if (!empty($me['study_time'])  && $me['study_time']  === $other['study_time'])  $score += 5;
    if (!empty($me['study_style']) && $me['study_style'] === $other['study_style']) $score += 5;
    if (!empty($me['level'])       && $me['level']       === $other['level'])       $score += 10;

    return min($score, 100);
}

$scored = array_map(fn($c) => ['user' => $c, 'score' => matchScore($me, $c)], $candidates);
usort($scored, fn($a, $b) => $b['score'] <=> $a['score']);

sendSuccess(array_slice($scored, 0, 5), 'Top matches found');
