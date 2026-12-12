<?php
// POST /api/mock/create { topic?, exam?, count, negative_mark? (0|0.25|0.33|0.5), minutes? }
// Generates a timed mock test. The timer starts now (ends_at in the response).
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mcq.php';
require_once __DIR__ . '/../../utils/mock.php';

@set_time_limit(180);
$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$db    = getDB();

$quota = assertAiQuota($db, $uid, 'mock');
$pro   = $quota['is_pro'];
$maxQ  = $pro ? PRO_MOCK_MAX_QUESTIONS : FREE_MOCK_MAX_QUESTIONS;
$count = (int) ($input['count'] ?? 10);
if ($count > $maxQ) {
    if (!$pro) sendError("Free mock tests have up to $maxQ questions. Pro unlocks 30–100 question tests (" . PRO_PRICE_LABEL . ').', 402);
    $count = $maxQ;
}
$count = max(5, $count);

$topic    = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 200);
$profile  = loadAspirant($db, $uid);
$exam     = mb_substr(trim((string) ($input['exam'] ?? '')) ?: ($profile['exam'] ?? 'General'), 0, 60);
$negative = (float) ($input['negative_mark'] ?? 0.25);
if (!in_array($negative, [0.0, 0.25, 0.33, 0.5], true)) $negative = 0.25;
$minutes  = (int) ($input['minutes'] ?? 0);
$duration = $minutes > 0 ? max(5, min(180, $minutes)) * 60 : $count * MOCK_SECONDS_PER_QUESTION;

// Spread a full-syllabus test across the student's weak subjects first, then everything else.
$focus = [];
if ($topic === '') {
    $focus = array_values(array_filter(array_merge($profile['weak_subjects'] ?? [], $profile['strong_subjects'] ?? [])));
}

try {
    $questions = generateMcqs($profile, $exam, $topic !== '' ? $topic : "full $exam syllabus", '', $count, $focus,
        'Match the real exam difficulty. Mix conceptual, numerical and fact-based questions. '
        . 'For topic, use broad syllabus sections of this exam (at most 8 different names across the test, spelled identically), not narrow sub-topics.');
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}
if (count($questions) < min(5, $count)) sendError('Could not prepare enough questions. Please try again.', 422);
if ($minutes <= 0) $duration = count($questions) * MOCK_SECONDS_PER_QUESTION;

$db->prepare(
    'INSERT INTO mock_tests (user_id, exam, topic, questions, question_count, duration_sec, negative_mark, status, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, \'active\', UTC_TIMESTAMP())'
)->execute([$uid, $exam, $topic, json_encode($questions, JSON_UNESCAPED_UNICODE), count($questions), $duration, $negative]);
$id = (int) $db->lastInsertId();

$row = loadMockTest($db, $id, $uid);
sendSuccess(mockSummary($row) + [
    'questions' => mockPublicQuestions($questions),
    'ai_quota'  => getAiQuotaStatus($db, $uid),
], 'Mock test ready');
