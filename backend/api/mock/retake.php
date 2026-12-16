<?php
// POST /api/mock/retake { id, only?: "all" | "wrong" }
// Starts a new timed attempt of a submitted test with the same questions, shuffled (question order and
// option order). "wrong" keeps only the questions answered wrong or skipped. Uses no AI, so it doesn't
// count against the mock-test allowance. The timer starts now.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mock.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$db    = getDB();

$row = loadMockTest($db, (int) ($input['id'] ?? 0), $uid);
if ($row['status'] !== 'submitted') sendError('Finish this test before retaking it', 409);

$only      = ($input['only'] ?? 'all') === 'wrong' ? 'wrong' : 'all';
$questions = json_decode($row['questions'], true) ?: [];
$answers   = json_decode((string) $row['answers'], true) ?: [];

if ($only === 'wrong') {
    $questions = array_values(array_filter($questions, function ($q, $i) use ($answers) {
        $choice = $answers[$i]['choice'] ?? null;
        return $choice === null || (int) $choice !== (int) $q['correct_option'];
    }, ARRAY_FILTER_USE_BOTH));
    if (!$questions) sendError('You got every question right. Nothing to retake.', 422);
}

// Shuffle questions and each question's options, keeping track of the right answer.
shuffle($questions);
foreach ($questions as &$q) {
    $opts    = array_values($q['options']);
    $order   = array_keys($opts);
    shuffle($order);
    $q['options']        = array_map(fn($k) => $opts[$k], $order);
    $q['correct_option'] = (int) array_search((int) $q['correct_option'], $order, true);
}
unset($q);

// Same time per question as the original attempt.
$perQuestion = max(30, (int) round((int) $row['duration_sec'] / max(1, (int) $row['question_count'])));
$duration    = count($questions) * $perQuestion;
$original    = (int) ($row['retake_of'] ?? 0) ?: (int) $row['id'];

$db->prepare(
    'INSERT INTO mock_tests (user_id, exam, topic, questions, question_count, duration_sec, negative_mark, status, retake_of, created_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, \'active\', ?, UTC_TIMESTAMP())'
)->execute([$uid, $row['exam'], $row['topic'], json_encode($questions, JSON_UNESCAPED_UNICODE), count($questions),
            $duration, $row['negative_mark'], $original]);

$new = loadMockTest($db, (int) $db->lastInsertId(), $uid);
sendSuccess(mockSummary($new) + ['questions' => mockPublicQuestions($questions)],
    $only === 'wrong' ? 'Retake of the questions you missed' : 'Retake ready');
