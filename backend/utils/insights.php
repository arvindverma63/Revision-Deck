<?php
/**
 * Weak-topic report (from mock tests + flashcard practice) and the weekly AI study plan.
 */
require_once __DIR__ . '/ai.php';

/** Accuracy per topic over the last 60 days, weakest first. */
function computeTopicStats(PDO $db, string $uid): array {
    $topics = [];
    $add = function (string $name, string $source, int $attempted, int $correct, ?string $last) use (&$topics) {
        $key = mb_strtolower(trim($name));
        if ($key === '' || $attempted <= 0) return;
        $topics[$key] ??= ['topic' => trim($name), 'sources' => [], 'attempted' => 0, 'correct' => 0, 'last_seen' => null];
        $topics[$key]['attempted'] += $attempted;
        $topics[$key]['correct']   += $correct;
        $topics[$key]['sources'][$source] = true;
        if ($last && ($topics[$key]['last_seen'] === null || $last > $topics[$key]['last_seen'])) $topics[$key]['last_seen'] = $last;
    };

    try {
        $st = $db->prepare("SELECT topic_stats, submitted_at FROM mock_tests
                            WHERE user_id = ? AND status = 'submitted' AND submitted_at > UTC_TIMESTAMP() - INTERVAL 60 DAY");
        $st->execute([$uid]);
        foreach ($st->fetchAll() as $r) {
            foreach (json_decode((string) $r['topic_stats'], true) ?: [] as $t) {
                $add((string) $t['topic'], 'mock', (int) $t['attempted'], (int) $t['correct'], $r['submitted_at']);
            }
        }
    } catch (PDOException $e) {
        // mock_tests not migrated yet
    }

    $st = $db->prepare(
        "SELECT d.title, SUM(ps.known) AS known, SUM(ps.total) AS total, MAX(ps.created_at) AS last
         FROM practice_sessions ps JOIN decks d ON d.id = ps.deck_id
         WHERE ps.user_id = ? AND ps.created_at > UTC_TIMESTAMP() - INTERVAL 60 DAY
         GROUP BY ps.deck_id, d.title"
    );
    $st->execute([$uid]);
    foreach ($st->fetchAll() as $r) {
        $add((string) $r['title'], 'flashcards', (int) $r['total'], (int) $r['known'], $r['last']);
    }

    $list = [];
    foreach ($topics as $t) {
        if ($t['attempted'] < 3) continue;
        $list[] = [
            'topic'     => mb_substr($t['topic'], 0, 80),
            'accuracy'  => (int) round(100 * $t['correct'] / $t['attempted']),
            'attempted' => $t['attempted'],
            'correct'   => $t['correct'],
            'sources'   => array_keys($t['sources']),
            'last_seen' => $t['last_seen'] ? gmdate('Y-m-d\TH:i:s\Z', strtotime($t['last_seen'] . ' UTC')) : null,
        ];
    }
    usort($list, fn($a, $b) => $a['accuracy'] <=> $b['accuracy'] ?: $b['attempted'] <=> $a['attempted']);
    return $list;
}

function weakTopicNames(array $stats, array $profile, int $n = 6): array {
    $weak = array_map(fn($t) => $t['topic'], array_filter($stats, fn($t) => $t['accuracy'] < 70));
    $weak = array_merge($weak, $profile['weak_subjects'] ?? []);
    return array_slice(array_values(array_unique(array_filter($weak))), 0, $n);
}

function formatStudyPlan(array $row): array {
    $plan = json_decode($row['plan'], true) ?: [];
    $done = json_decode((string) $row['done'], true) ?: [];
    $total = 0; $completed = 0;
    foreach (($plan['days'] ?? []) as $d => $day) {
        foreach (($day['tasks'] ?? []) as $t => $_) {
            $total++;
            if (!empty($done["$d.$t"])) $completed++;
        }
    }
    return [
        'id'         => (int) $row['id'],
        'summary'    => $plan['summary'] ?? '',
        'focus'      => $plan['focus'] ?? [],
        'days'       => $plan['days'] ?? [],
        'done'       => array_keys(array_filter($done)),
        'progress'   => $total ? (int) round(100 * $completed / $total) : 0,
        'created_at' => gmdate('Y-m-d\TH:i:s\Z', strtotime($row['created_at'] . ' UTC')),
        'renews_at'  => gmdate('Y-m-d\TH:i:s\Z', strtotime($row['created_at'] . ' UTC') + 7 * 86400),
    ];
}

/**
 * Asks the AI for a 7-day plan built around the weakest topics, the student's daily hours, and how much of last
 * week's plan they finished (so the load adapts). Returns the stored row.
 * @throws RuntimeException
 */
function generateStudyPlan(PDO $db, string $uid, array $profile, array $stats, ?array $previous): array {
    $exam  = $profile['exam'] ?? 'your exam';
    $hours = (float) ($profile['daily_hours'] ?? 0) ?: 3;
    $weak  = weakTopicNames($stats, $profile);
    $strong = array_slice(array_map(fn($t) => $t['topic'], array_reverse(array_filter($stats, fn($t) => $t['accuracy'] >= 80))), 0, 4);

    $lines = ["Make a 7-day study plan for an Indian student preparing for $exam.", aspirantContext($profile, $exam)];
    $lines[] = "They can study about $hours hours a day.";
    if ($weak)   $lines[] = 'Weakest topics (most time here): ' . implode(', ', $weak);
    if ($strong) $lines[] = 'Strong topics (light revision only): ' . implode(', ', $strong);
    if ($stats)  $lines[] = 'Recent accuracy: ' . implode('; ', array_map(fn($t) => "{$t['topic']} {$t['accuracy']}%", array_slice($stats, 0, 10)));
    if ($previous) {
        $lines[] = "Last week they completed {$previous['progress']}% of their plan. "
            . ($previous['progress'] < 50 ? 'Make this week lighter and more realistic.' : ($previous['progress'] >= 85 ? 'They can handle a bit more.' : 'Keep a similar load.'));
    }
    $lines[] = 'Each day: a focus and 2-4 concrete tasks (revise notes, practise flashcards, solve PYQs, take a short mock test, learn a new concept), '
        . 'each with minutes; total minutes per day should roughly match their hours. Include one mock test day and one lighter revision day. '
        . 'Return JSON only: {"summary":"one or two sentences","focus":["topic",...],"days":[{"day":"Day 1","focus":"...","tasks":[{"title":"...","minutes":45,"type":"revise|practice|pyq|mock|learn"}]}]}';

    $raw = groqChat([['role' => 'user', 'content' => implode("\n", array_filter($lines))]], 2500, true, 'low');
    $plan = json_decode($raw, true);
    if (!is_array($plan) && preg_match('/\{[\s\S]*\}/', $raw, $m)) $plan = json_decode($m[0], true);
    if (!is_array($plan) || empty($plan['days']) || !is_array($plan['days'])) throw new RuntimeException('Could not build a study plan. Please try again.');

    $days = [];
    foreach (array_slice($plan['days'], 0, 7) as $i => $d) {
        if (!is_array($d)) continue;
        $tasks = [];
        foreach (array_slice((array) ($d['tasks'] ?? []), 0, 5) as $t) {
            if (!is_array($t) || trim((string) ($t['title'] ?? '')) === '') continue;
            $type = in_array($t['type'] ?? '', ['revise', 'practice', 'pyq', 'mock', 'learn'], true) ? $t['type'] : 'revise';
            $tasks[] = ['title' => mb_substr(trim($t['title']), 0, 160), 'minutes' => max(10, min(240, (int) ($t['minutes'] ?? 30))), 'type' => $type];
        }
        $days[] = ['day' => 'Day ' . ($i + 1), 'focus' => mb_substr(trim((string) ($d['focus'] ?? '')), 0, 80), 'tasks' => $tasks];
    }
    $clean = [
        'summary' => mb_substr(trim((string) ($plan['summary'] ?? '')), 0, 400),
        'focus'   => array_slice(array_map(fn($f) => mb_substr((string) $f, 0, 60), (array) ($plan['focus'] ?? $weak)), 0, 6),
        'days'    => $days,
    ];
    $db->prepare('INSERT INTO study_plans (user_id, plan, done, created_at) VALUES (?, ?, \'{}\', UTC_TIMESTAMP())')
       ->execute([$uid, json_encode($clean, JSON_UNESCAPED_UNICODE)]);
    $st = $db->prepare('SELECT * FROM study_plans WHERE id = ?');
    $st->execute([(int) $db->lastInsertId()]);
    return $st->fetch();
}
