<?php
// POST /api/mock/submit { test_id, answers: [{ index, choice: int|null, time_sec }] }
// Grades once; a second submit returns the stored report. Answers sent after the time limit (+60 s grace) still
// grade, but time_taken is capped at the duration.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mock.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$id    = (int) ($input['test_id'] ?? 0);
if ($id <= 0) sendError('test_id is required');

$db  = getDB();
$row = loadMockTest($db, $id, $uid);
$pro = isUserPro($db, $uid);

if ($row['status'] !== 'submitted') {
    $questions = json_decode($row['questions'], true) ?: [];
    $answers = [];
    foreach ((array) ($input['answers'] ?? []) as $a) {
        if (!is_array($a)) continue;
        $i = (int) ($a['index'] ?? -1);
        if (!isset($questions[$i])) continue;
        $choice = $a['choice'] ?? null;
        $choice = is_numeric($choice) && (int) $choice >= 0 && (int) $choice < count($questions[$i]['options']) ? (int) $choice : null;
        $answers[$i] = ['choice' => $choice, 'time_sec' => max(0, min(3600, (int) ($a['time_sec'] ?? 0)))];
    }
    [$correct, $wrong, $skipped, $score, $topics] = gradeMock($questions, $answers, (float) $row['negative_mark']);
    $elapsed = time() - strtotime($row['created_at'] . ' UTC');
    $taken   = max(1, min((int) $row['duration_sec'], $elapsed));

    $db->prepare(
        "UPDATE mock_tests SET status = 'submitted', answers = ?, score = ?, correct = ?, wrong = ?, skipped = ?,
                time_taken_sec = ?, topic_stats = ?, submitted_at = UTC_TIMESTAMP()
         WHERE id = ? AND status = 'active'"
    )->execute([json_encode($answers), $score, $correct, $wrong, $skipped, $taken,
                json_encode($topics, JSON_UNESCAPED_UNICODE), $id]);
    $db->prepare('UPDATE users SET last_active = NOW() WHERE id = ?')->execute([$uid]);
    $row = loadMockTest($db, $id, $uid);
}

sendSuccess(mockReport($row, $pro), 'Test submitted');
