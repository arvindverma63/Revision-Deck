<?php
// GET /api/mock/list — the user's last 30 mock tests plus the current mock allowance.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mock.php';

$uid = authenticate();
$db  = getDB();
$st  = $db->prepare(
    'SELECT id, exam, topic, question_count, duration_sec, negative_mark, status, score, correct, wrong, skipped,
            time_taken_sec, created_at, submitted_at, retake_of
     FROM mock_tests WHERE user_id = ? ORDER BY id DESC LIMIT 30'
);
$st->execute([$uid]);
$quota = getAiQuotaStatus($db, $uid);

sendSuccess([
    'tests' => array_map('mockSummary', $st->fetchAll()),
    'allowance' => [
        'is_pro'        => $quota['is_pro'],
        'used'          => $quota['mock_used'],
        'limit'         => $quota['mock_limit'],
        'remaining'     => $quota['mock_remaining'],
        'period'        => $quota['mock_period'],
        'max_questions' => $quota['mock_max_questions'],
    ],
]);
