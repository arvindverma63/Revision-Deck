<?php
/**
 * Timed mock tests. Questions (with answers) stay on the server; the app only gets the answers after submitting.
 * Free: 1 test per 7 days, up to 10 questions, basic score. Pro: 5 tests/day, up to 100 questions, full report
 * (accuracy per topic, time per question, topics to revise).
 */
require_once __DIR__ . '/response.php';

const MOCK_SECONDS_PER_QUESTION = 72; // 1.2 minutes, like most Indian objective papers

function mockIso(?string $ts): ?string {
    return $ts ? gmdate('Y-m-d\TH:i:s\Z', strtotime($ts . ' UTC')) : null;
}

function loadMockTest(PDO $db, int $id, string $uid): array {
    $st = $db->prepare('SELECT * FROM mock_tests WHERE id = ? AND user_id = ?');
    $st->execute([$id, $uid]);
    $row = $st->fetch();
    if (!$row) sendError('Mock test not found', 404);
    return $row;
}

/** Questions without answers, for a test in progress. */
function mockPublicQuestions(array $questions): array {
    return array_map(fn($q, $i) => [
        'index'    => $i,
        'question' => $q['question'],
        'options'  => $q['options'],
        'topic'    => $q['topic'] ?? '',
    ], $questions, array_keys($questions));
}

function mockSummary(array $row): array {
    $submitted = $row['status'] === 'submitted';
    $total     = (int) $row['question_count'];
    $maxScore  = $total;
    return [
        'id'             => (int) $row['id'],
        'exam'           => $row['exam'],
        'topic'          => $row['topic'],
        'question_count' => $total,
        'duration_sec'   => (int) $row['duration_sec'],
        'negative_mark'  => (float) $row['negative_mark'],
        'status'         => $row['status'],
        'score'          => $submitted ? (float) $row['score'] : null,
        'max_score'      => $maxScore,
        'correct'        => $submitted ? (int) $row['correct'] : null,
        'wrong'          => $submitted ? (int) $row['wrong'] : null,
        'skipped'        => $submitted ? (int) $row['skipped'] : null,
        'accuracy'       => $submitted && ((int) $row['correct'] + (int) $row['wrong']) > 0
            ? round(100 * (int) $row['correct'] / ((int) $row['correct'] + (int) $row['wrong']))
            : null,
        'time_taken_sec' => $submitted ? (int) $row['time_taken_sec'] : null,
        'created_at'     => mockIso($row['created_at']),
        'submitted_at'   => mockIso($row['submitted_at']),
        'retake_of'      => isset($row['retake_of']) ? (int) $row['retake_of'] : null,
        'ends_at'        => gmdate('Y-m-d\TH:i:s\Z', strtotime($row['created_at'] . ' UTC') + (int) $row['duration_sec']),
    ];
}

/**
 * Full result for a submitted test. Pro gets topic stats, per-question time and revision advice;
 * Free gets the score and the answer review only (report_locked = true).
 */
function mockReport(array $row, bool $pro): array {
    $questions = json_decode($row['questions'], true) ?: [];
    $answers   = json_decode((string) $row['answers'], true) ?: [];
    $review = [];
    foreach ($questions as $i => $q) {
        $a = $answers[$i] ?? ['choice' => null, 'time_sec' => 0];
        $item = [
            'index'          => $i,
            'question'       => $q['question'],
            'options'        => $q['options'],
            'topic'          => $q['topic'] ?? '',
            'correct_option' => (int) $q['correct_option'],
            'choice'         => $a['choice'],
            'is_correct'     => $a['choice'] !== null && (int) $a['choice'] === (int) $q['correct_option'],
            'explanation'    => $q['explanation'] ?? '',
        ];
        if ($pro) $item['time_sec'] = (int) ($a['time_sec'] ?? 0);
        $review[] = $item;
    }

    $out = mockSummary($row) + ['review' => $review, 'report_locked' => !$pro];
    if ($pro) {
        $topics = json_decode((string) $row['topic_stats'], true) ?: [];
        $out['topics'] = $topics;
        $out['revise'] = array_values(array_map(fn($t) => $t['topic'],
            array_slice(array_filter($topics, fn($t) => $t['attempted'] === 0 || $t['accuracy'] < 60), 0, 6)));
        $times = array_map(fn($r) => $r['time_sec'], $review);
        $out['avg_time_sec'] = $times ? (int) round(array_sum($times) / count($times)) : 0;
        arsort($times);
        $out['slowest'] = array_slice(array_keys($times), 0, 3);
    }
    return $out;
}

/** Grades $answers and returns [correct, wrong, skipped, score, topicStats]. */
function gradeMock(array $questions, array $answers, float $negative): array {
    $correct = $wrong = $skipped = 0;
    $topics = [];
    foreach ($questions as $i => $q) {
        $t = $q['topic'] ?? 'General';
        $topics[$t] ??= ['topic' => $t, 'total' => 0, 'attempted' => 0, 'correct' => 0, 'time_sec' => 0];
        $topics[$t]['total']++;
        $choice = $answers[$i]['choice'] ?? null;
        $topics[$t]['time_sec'] += (int) ($answers[$i]['time_sec'] ?? 0);
        if ($choice === null) { $skipped++; continue; }
        $topics[$t]['attempted']++;
        if ((int) $choice === (int) $q['correct_option']) { $correct++; $topics[$t]['correct']++; }
        else $wrong++;
    }
    foreach ($topics as &$t) {
        $t['accuracy'] = $t['attempted'] > 0 ? (int) round(100 * $t['correct'] / $t['attempted']) : 0;
    }
    unset($t);
    $list = array_values($topics);
    usort($list, fn($a, $b) => $a['accuracy'] <=> $b['accuracy'] ?: $b['total'] <=> $a['total']);
    $score = round($correct - $negative * $wrong, 2);
    return [$correct, $wrong, $skipped, $score, $list];
}
