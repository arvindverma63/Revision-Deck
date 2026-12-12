<?php
// GET /api/insights/report — weak/strong topics from mock tests and flashcard practice (last 60 days).
// Free sees the totals and the single weakest topic; Pro sees every topic.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/insights.php';

$uid   = authenticate();
$db    = getDB();
$pro   = isUserPro($db, $uid);
$stats = computeTopicStats($db, $uid);

$totals = ['mock_tests' => 0, 'mock_questions' => 0, 'practice_sessions' => 0, 'cards_reviewed' => 0];
try {
    $st = $db->prepare("SELECT COUNT(*), COALESCE(SUM(correct + wrong), 0) FROM mock_tests
                        WHERE user_id = ? AND status = 'submitted' AND submitted_at > UTC_TIMESTAMP() - INTERVAL 60 DAY");
    $st->execute([$uid]);
    [$totals['mock_tests'], $totals['mock_questions']] = array_map('intval', $st->fetch(PDO::FETCH_NUM));
} catch (PDOException $e) {}
$st = $db->prepare('SELECT COUNT(*), COALESCE(SUM(total), 0) FROM practice_sessions WHERE user_id = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 60 DAY');
$st->execute([$uid]);
[$totals['practice_sessions'], $totals['cards_reviewed']] = array_map('intval', $st->fetch(PDO::FETCH_NUM));

$weak   = array_values(array_filter($stats, fn($t) => $t['accuracy'] < 70));
$strong = array_values(array_reverse(array_filter($stats, fn($t) => $t['accuracy'] >= 80)));

sendSuccess([
    'is_pro'       => $pro,
    'totals'       => $totals,
    'topics'       => $pro ? $stats : array_slice($weak, 0, 1),
    'weak'         => $pro ? array_slice($weak, 0, 8) : array_slice($weak, 0, 1),
    'strong'       => $pro ? array_slice($strong, 0, 5) : [],
    'locked_count' => $pro ? 0 : max(0, count($stats) - min(1, count($weak))),
    'has_data'     => count($stats) > 0,
]);
