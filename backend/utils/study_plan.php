<?php
/**
 * Weekly AI study plan, set up by the student.
 *
 * Settings (study_plan_settings): weekly topics, minutes a day, study days, intensity, preferred task types,
 * a goal, a daily quiz and a weekly test. The AI writes the study tasks; the server lays them on real dates
 * (IST), marks rest days and adds the daily quiz and weekly test itself, so those are always there.
 *
 * Plan JSON: {summary, focus[], weekly_topics[], start_date, days:[{date, day, focus, rest, tasks:[{id, title,
 * minutes, type, auto?, quiz?, topic?, count?}]}], adjust_log[]}. `done` is a map of task id => true.
 * Plans made before this file have no ids or dates; formatStudyPlan() fills them in ("d.t" ids, so old ticks
 * still count).
 */
require_once __DIR__ . '/ai.php';
require_once __DIR__ . '/insights.php';
require_once __DIR__ . '/exam_profile.php';

const PLAN_TASK_TYPES  = ['learn', 'revise', 'practice', 'pyq', 'mock'];
const PLAN_ALL_TYPES   = ['learn', 'revise', 'practice', 'pyq', 'mock', 'quiz', 'custom'];
const PLAN_BUILDS_PER_DAY  = 5;   // new plans (setup / rebuild) per 24 hours
const PLAN_ADJUSTS_PER_DAY = 5;   // "Ask AI to adjust" per plan per 24 hours
const PLAN_MAX_TASKS_PER_DAY = 8;

function planTz(): DateTimeZone { return new DateTimeZone('Asia/Kolkata'); }
function planToday(): string { return (new DateTime('now', planTz()))->format('Y-m-d'); }

/** Current affairs suits UPSC/state PSC/SSC/banking/defence/police; other exams get a quiz on the day's topic. */
function planDefaultQuizKind(string $exam): string {
    return examHasCurrentAffairs($exam) ? 'current_affairs' : 'topic';
}

function planDefaults(array $profile): array {
    $hours = (float) ($profile['daily_hours'] ?? 0) ?: 3;
    return [
        'weekly_topics' => [],
        'daily_minutes' => (int) max(30, min(600, round($hours * 60))),
        'study_days'    => [1, 2, 3, 4, 5, 6, 7],
        'intensity'     => 'balanced',
        'task_types'    => PLAN_TASK_TYPES,
        'daily_quiz'    => true,
        'quiz_kind'     => 'auto',
        'weekly_test'   => true,
        'goal'          => '',
    ];
}

function cleanPlanSettings(array $in, array $profile): array {
    $s = planDefaults($profile);
    if (isset($in['weekly_topics']) && is_array($in['weekly_topics'])) {
        $topics = [];
        foreach ($in['weekly_topics'] as $t) {
            $t = trim(preg_replace('/\s+/', ' ', (string) $t));
            if ($t !== '' && !in_array(mb_strtolower($t), array_map('mb_strtolower', $topics), true)) $topics[] = mb_substr($t, 0, 60);
        }
        $s['weekly_topics'] = array_slice($topics, 0, 8);
    }
    if (isset($in['daily_minutes'])) $s['daily_minutes'] = max(30, min(600, (int) $in['daily_minutes']));
    if (isset($in['study_days']) && is_array($in['study_days'])) {
        $days = array_values(array_unique(array_filter(array_map('intval', $in['study_days']), fn($d) => $d >= 1 && $d <= 7)));
        sort($days);
        $s['study_days'] = $days ?: [1, 2, 3, 4, 5, 6, 7];
    }
    if (in_array($in['intensity'] ?? '', ['light', 'balanced', 'intense'], true)) $s['intensity'] = $in['intensity'];
    if (isset($in['task_types']) && is_array($in['task_types'])) {
        $types = array_values(array_intersect(PLAN_TASK_TYPES, array_map('strval', $in['task_types'])));
        $s['task_types'] = $types ?: PLAN_TASK_TYPES;
    }
    if (array_key_exists('daily_quiz', $in))  $s['daily_quiz']  = (bool) $in['daily_quiz'];
    if (array_key_exists('weekly_test', $in)) $s['weekly_test'] = (bool) $in['weekly_test'];
    if (in_array($in['quiz_kind'] ?? '', ['auto', 'current_affairs', 'topic'], true)) $s['quiz_kind'] = $in['quiz_kind'];
    if (isset($in['goal'])) $s['goal'] = mb_substr(trim((string) $in['goal']), 0, 200);
    return $s;
}

/** @return array{0: array, 1: bool} settings and whether the student has saved them */
function loadPlanSettings(PDO $db, string $uid, array $profile): array {
    try {
        $st = $db->prepare('SELECT settings FROM study_plan_settings WHERE user_id = ?');
        $st->execute([$uid]);
        $raw = $st->fetchColumn();
    } catch (PDOException $e) {
        $raw = false; // table not migrated yet
    }
    if ($raw === false) return [planDefaults($profile), false];
    return [cleanPlanSettings(json_decode((string) $raw, true) ?: [], $profile), true];
}

function savePlanSettings(PDO $db, string $uid, array $settings): void {
    $db->prepare('INSERT INTO study_plan_settings (user_id, settings, updated_at) VALUES (?, ?, UTC_TIMESTAMP())
                  ON DUPLICATE KEY UPDATE settings = VALUES(settings), updated_at = VALUES(updated_at)')
       ->execute([$uid, json_encode($settings, JSON_UNESCAPED_UNICODE)]);
}

function planTaskId(): string { return bin2hex(random_bytes(4)); }

function cleanPlanTask(array $t, array $allowed = PLAN_ALL_TYPES): ?array {
    $title = mb_substr(trim(preg_replace('/\s+/', ' ', (string) ($t['title'] ?? ''))), 0, 160);
    if ($title === '') return null;
    $type = in_array($t['type'] ?? '', $allowed, true) ? $t['type'] : 'revise';
    $out = [
        'id'      => preg_match('/^[\w.]{1,20}$/', (string) ($t['id'] ?? '')) ? (string) $t['id'] : planTaskId(),
        'title'   => $title,
        'minutes' => max(5, min(300, (int) ($t['minutes'] ?? 30))),
        'type'    => $type,
    ];
    foreach (['auto', 'quiz', 'topic', 'count'] as $k) if (isset($t[$k])) $out[$k] = $t[$k];
    return $out;
}

/** Seven dates from today (IST) with weekday info; rest days are the ones not in study_days. */
function planCalendar(array $settings, ?string $start = null): array {
    $d = new DateTime($start ?? planToday(), planTz());
    $out = [];
    for ($i = 0; $i < 7; $i++) {
        $out[] = [
            'date' => $d->format('Y-m-d'),
            'day'  => $d->format('D j M'),
            'rest' => !in_array((int) $d->format('N'), $settings['study_days'], true),
        ];
        $d->modify('+1 day');
    }
    return $out;
}

/** Removes and re-adds the daily quiz on every study day and the weekly test on the last study day. */
function applyAutoTasks(array $days, array $settings, string $exam, array $weeklyTopics, string $today): array {
    // A current-affairs quiz only for exams that test it, even if chosen earlier or under another exam.
    $kind = $settings['quiz_kind'] === 'auto' || !examHasCurrentAffairs($exam) ? planDefaultQuizKind($exam) : $settings['quiz_kind'];
    $lastStudy = -1;
    foreach ($days as $i => $day) if (empty($day['rest'])) $lastStudy = $i;

    foreach ($days as $i => &$day) {
        $day['tasks'] = array_values(array_filter($day['tasks'] ?? [], fn($t) => empty($t['auto'])));
        if (!empty($day['rest']) || preg_match('/^(rest|free|off|break)\b/i', (string) ($day['focus'] ?? ''))) continue;
        $testDay = $settings['weekly_test'] && $i === $lastStudy && $day['date'] >= $today;
        if ($settings['daily_quiz'] && !$testDay) {
            $topic = $day['focus'] !== '' ? $day['focus'] : ($weeklyTopics[0] ?? '');
            $day['tasks'][] = $kind === 'current_affairs'
                ? ['id' => 'q' . str_replace('-', '', $day['date']), 'title' => "Daily current-affairs quiz", 'minutes' => 10,
                   'type' => 'quiz', 'auto' => true, 'quiz' => 'current_affairs']
                : ['id' => 'q' . str_replace('-', '', $day['date']), 'title' => 'Daily quiz: ' . ($topic ?: 'mixed topics'), 'minutes' => 10,
                   'type' => 'quiz', 'auto' => true, 'quiz' => 'topic', 'topic' => $topic, 'count' => 10];
        }
        if ($testDay) {
            $topic = implode(', ', array_slice($weeklyTopics, 0, 6));
            $day['tasks'][] = ['id' => 'w' . str_replace('-', '', $day['date']),
                'title' => 'Weekly test' . ($topic !== '' ? ": $topic" : ''), 'minutes' => 35,
                'type' => 'mock', 'auto' => true, 'topic' => $topic, 'count' => 30];
        }
    }
    unset($day);
    return $days;
}

function planAiJson(string $prompt): array {
    $raw = groqChat([['role' => 'user', 'content' => $prompt]], 3000, true, 'low');
    $data = json_decode($raw, true);
    if (!is_array($data) && preg_match('/\{[\s\S]*\}/', $raw, $m)) $data = json_decode($m[0], true);
    if (!is_array($data) || empty($data['days']) || !is_array($data['days'])) {
        throw new RuntimeException('Could not build a study plan. Please try again.');
    }
    return $data;
}

function planIntensityLine(array $s): string {
    return match ($s['intensity']) {
        'light'   => 'Keep it light: about ' . (int) round($s['daily_minutes'] * 0.8) . ' minutes a day, mostly revision, nothing overwhelming.',
        'intense' => 'Make it intense: use the full ' . $s['daily_minutes'] . ' minutes or slightly more, with plenty of PYQs and practice.',
        default   => "Use about {$s['daily_minutes']} minutes a day with a healthy mix of tasks.",
    };
}

/**
 * Builds a new 7-day plan from the settings and recent results, saves it, and returns the stored row.
 * @throws RuntimeException
 */
function generateStudyPlan(PDO $db, string $uid, array $profile, array $stats, ?array $previous, ?array $settings = null): array {
    $settings ??= planDefaults($profile);
    $exam   = studentExam($profile) ?: ($profile['exam'] ?? 'their exam');
    $weak   = weakTopicNames($stats, $profile);
    $strong = array_slice(array_map(fn($t) => $t['topic'], array_reverse(array_filter($stats, fn($t) => $t['accuracy'] >= 80))), 0, 4);
    $weekly = $settings['weekly_topics'] ?: array_slice($weak, 0, 4);
    $cal    = planCalendar($settings);
    $study  = array_values(array_filter($cal, fn($d) => !$d['rest']));
    if (!$study) $study = $cal;

    $quizMin = $settings['daily_quiz'] ? 10 : 0;
    $lines = ["Make a study plan for an Indian student preparing for $exam.", aspirantContext($profile, $exam),
              examSyllabusLine(examSubjects($db, $exam))];
    $lines[] = 'Study days (one entry each, in this order): ' . implode(', ', array_map(fn($d) => "{$d['day']} ({$d['date']})", $study)) . '.';
    $lines[] = planIntensityLine($settings) . ($quizMin ? " A 10-minute quiz is added to each day separately, so plan about " . max(20, $settings['daily_minutes'] - $quizMin) . ' minutes of other tasks.' : '');
    if ($settings['weekly_topics']) $lines[] = 'This week the student wants to cover: ' . implode(', ', $settings['weekly_topics']) . '. Spread these across the days and make sure every one gets real time.';
    elseif ($weak) $lines[] = 'No topics chosen, so focus on their weakest topics: ' . implode(', ', $weak) . '.';
    if ($settings['weekly_topics']) $lines[] = 'Stick to these topics only. Do not add other subjects.';
    if ($strong && !$settings['weekly_topics']) $lines[] = 'Strong topics (light revision only): ' . implode(', ', $strong) . '.';
    if ($settings['goal'] !== '') $lines[] = "Their goal for this week: \"{$settings['goal']}\".";
    if ($settings['weekly_test']) $lines[] = 'A weekly test is added on the last study day separately; keep that day a bit lighter.';
    if ($previous) {
        $lines[] = "Last week they completed {$previous['progress']}% of their plan. "
            . ($previous['progress'] < 50 ? 'Make this week lighter and more realistic.' : ($previous['progress'] >= 85 ? 'They can handle a bit more.' : 'Keep a similar load.'));
    }
    $types = implode('|', $settings['task_types']);
    $lines[] = "Each day: a short focus (2-4 words, usually a topic) and 2-5 concrete, specific tasks using only these types: $types. "
        . 'Name real subtopics (e.g. "Revise Fundamental Rights: Articles 12-35"), not vague tasks. Give minutes for each. '
        . 'Never add quiz, MCQ or test tasks yourself, and every focus must be a topic, never "Weekly test" or "Revision". '
        . 'Return JSON only: {"summary":"one or two encouraging sentences","focus":["topic",...],'
        . '"days":[{"date":"YYYY-MM-DD","focus":"...","tasks":[{"title":"...","minutes":45,"type":"' . $settings['task_types'][0] . '"}]}]}';

    $plan = planAiJson(implode("\n", array_filter($lines)));

    $byDate = [];
    foreach (array_values(array_filter($plan['days'], 'is_array')) as $i => $d) {
        $date = isset($study[$i]) ? $study[$i]['date'] : null;
        if ($date) $byDate[$date] = $d;
    }
    $days = [];
    foreach ($cal as $c) {
        $src = $byDate[$c['date']] ?? null;
        $tasks = [];
        if (!$c['rest'] && $src) {
            foreach (array_slice((array) ($src['tasks'] ?? []), 0, 5) as $t) {
                if (!is_array($t) || !($clean = cleanPlanTask($t, $settings['task_types']))) continue;
                if (($settings['daily_quiz'] || $settings['weekly_test']) && preg_match('/\b(quiz|mcqs?|mock test|weekly test)\b/i', $clean['title'])) continue;
                $tasks[] = $clean;
            }
        }
        $days[] = [
            'date'  => $c['date'],
            'day'   => $c['day'],
            'rest'  => $c['rest'] || !$src,
            'focus' => $c['rest'] ? 'Rest day' : mb_substr(trim((string) ($src['focus'] ?? '')), 0, 60),
            'tasks' => $tasks,
        ];
    }
    $days = applyAutoTasks($days, $settings, $exam, $weekly, planToday());

    $clean = [
        'summary'       => mb_substr(trim((string) ($plan['summary'] ?? '')), 0, 400),
        'focus'         => array_slice(array_map(fn($f) => mb_substr((string) $f, 0, 60), (array) ($plan['focus'] ?? $weekly)), 0, 6),
        'weekly_topics' => $weekly,
        'start_date'    => $cal[0]['date'],
        'settings'      => $settings,
        'days'          => $days,
        'adjust_log'    => [],
    ];
    $db->prepare('INSERT INTO study_plans (user_id, plan, done, created_at) VALUES (?, ?, \'{}\', UTC_TIMESTAMP())')
       ->execute([$uid, json_encode($clean, JSON_UNESCAPED_UNICODE)]);
    $st = $db->prepare('SELECT * FROM study_plans WHERE id = ?');
    $st->execute([(int) $db->lastInsertId()]);
    return $st->fetch();
}

/** Plan JSON with ids and dates filled in (older plans have neither). */
function normalizePlan(array $row): array {
    $plan = json_decode($row['plan'], true) ?: [];
    $start = $plan['start_date'] ?? (new DateTime($row['created_at'] . ' UTC'))->setTimezone(planTz())->format('Y-m-d');
    $plan['start_date'] = $start;
    $plan['days'] = array_values(is_array($plan['days'] ?? null) ? $plan['days'] : []);
    foreach ($plan['days'] as $d => &$day) {
        if (empty($day['date'])) {
            $dt = (new DateTime($start, planTz()))->modify("+$d day");
            $day['date'] = $dt->format('Y-m-d');
            $day['day']  = $dt->format('D j M');
        }
        $day['rest'] = !empty($day['rest']);
        $day['focus'] = (string) ($day['focus'] ?? '');
        $day['tasks'] = array_values(is_array($day['tasks'] ?? null) ? $day['tasks'] : []);
        foreach ($day['tasks'] as $t => &$task) {
            if (empty($task['id'])) $task['id'] = "$d.$t";
        }
        unset($task);
    }
    unset($day);
    return $plan;
}

function savePlanJson(PDO $db, int $id, array $plan, ?array $done = null): void {
    if ($done === null) {
        $db->prepare('UPDATE study_plans SET plan = ? WHERE id = ?')->execute([json_encode($plan, JSON_UNESCAPED_UNICODE), $id]);
    } else {
        $db->prepare('UPDATE study_plans SET plan = ?, done = ? WHERE id = ?')
           ->execute([json_encode($plan, JSON_UNESCAPED_UNICODE), json_encode((object) $done), $id]);
    }
}

function formatStudyPlan(array $row): array {
    $plan = normalizePlan($row);
    $done = json_decode((string) $row['done'], true) ?: [];
    $ids = [];
    foreach ($plan['days'] as $day) foreach ($day['tasks'] as $t) $ids[$t['id']] = true;
    $done = array_intersect_key(array_filter($done), $ids);
    $today = planToday();
    $todayIndex = null;
    foreach ($plan['days'] as $i => $day) if ($day['date'] === $today) $todayIndex = $i;
    $adjusts = array_filter($plan['adjust_log'] ?? [], fn($t) => $t > time() - 86400);
    return [
        'id'            => (int) $row['id'],
        'summary'       => $plan['summary'] ?? '',
        'focus'         => $plan['focus'] ?? [],
        'weekly_topics' => $plan['weekly_topics'] ?? ($plan['focus'] ?? []),
        'start_date'    => $plan['start_date'],
        'today_index'   => $todayIndex,
        'days'          => $plan['days'],
        'done'          => array_keys($done),
        'progress'      => $ids ? (int) round(100 * count($done) / count($ids)) : 0,
        'adjusts_left'  => max(0, PLAN_ADJUSTS_PER_DAY - count($adjusts)),
        'created_at'    => gmdate('Y-m-d\TH:i:s\Z', strtotime($row['created_at'] . ' UTC')),
        'renews_at'     => gmdate('Y-m-d\TH:i:s\Z', strtotime($row['created_at'] . ' UTC') + 7 * 86400),
    ];
}

/**
 * Rewrites the not-yet-done tasks from today onward following the student's instruction
 * ("make it lighter", "I'm busy on Friday", "more PYQs"). Done tasks and past days stay as they are.
 * @throws RuntimeException
 */
function adjustStudyPlan(PDO $db, array $row, array $profile, array $settings, string $instruction): array {
    $plan  = normalizePlan($row);
    $done  = json_decode((string) $row['done'], true) ?: [];
    $today = planToday();
    $exam  = studentExam($profile) ?: ($profile['exam'] ?? 'their exam');

    $future = [];
    foreach ($plan['days'] as $i => $day) {
        if ($day['date'] < $today) continue;
        $pending = array_values(array_filter($day['tasks'], fn($t) => empty($t['auto']) && empty($done[$t['id']])));
        $future[] = ['date' => $day['date'], 'day' => $day['day'], 'rest' => $day['rest'], 'focus' => $day['focus'],
                     'tasks' => array_map(fn($t) => ['title' => $t['title'], 'minutes' => $t['minutes'], 'type' => $t['type']], $pending)];
    }
    if (!$future) throw new RuntimeException('This plan has ended. Build a new one instead.');

    $prompt = implode("\n", array_filter([
        "You are adjusting a student's study plan for $exam. " . aspirantContext($profile, $exam),
        examSyllabusLine(examSubjects($db, $exam)),
        planIntensityLine($settings),
        $plan['weekly_topics'] ? 'Weekly topics: ' . implode(', ', $plan['weekly_topics']) . '.' : '',
        "The student asks: \"$instruction\"",
        'Here are the remaining days with their unfinished tasks (JSON): ' . json_encode($future, JSON_UNESCAPED_UNICODE),
        'Rewrite these days to follow the request. Keep the same dates. A day may become a rest day ("rest": true, no tasks) '
        . 'if the student asks for it. Use only these task types: ' . implode('|', PLAN_TASK_TYPES) . '. Quizzes and the weekly test are added automatically; do not add them.',
        'Return JSON only: {"summary":"one sentence on what changed","days":[{"date":"YYYY-MM-DD","rest":false,"focus":"...","tasks":[{"title":"...","minutes":30,"type":"revise"}]}]}',
    ]));
    $ai = planAiJson($prompt);
    $byDate = [];
    foreach ($ai['days'] as $d) if (is_array($d) && isset($d['date'])) $byDate[(string) $d['date']] = $d;

    foreach ($plan['days'] as &$day) {
        if ($day['date'] < $today || !isset($byDate[$day['date']])) continue;
        $src = $byDate[$day['date']];
        $kept = array_values(array_filter($day['tasks'], fn($t) => empty($t['auto']) && !empty($done[$t['id']])));
        $new = [];
        foreach (array_slice((array) ($src['tasks'] ?? []), 0, 5) as $t) {
            if (is_array($t) && ($clean = cleanPlanTask($t, PLAN_TASK_TYPES))) $new[] = $clean;
        }
        $day['rest']  = !empty($src['rest']) && !$kept;
        $day['focus'] = $day['rest'] ? 'Rest day' : mb_substr(trim((string) ($src['focus'] ?? $day['focus'])), 0, 60);
        $day['tasks'] = $day['rest'] ? [] : array_merge($kept, $new);
    }
    unset($day);

    $plan['days'] = applyAutoTasks($plan['days'], $settings, $exam, $plan['weekly_topics'] ?? [], $today);
    // Keep the ticks on auto tasks that survived (same ids).
    if (!empty($ai['summary'])) $plan['last_change'] = mb_substr(trim((string) $ai['summary']), 0, 200);
    $plan['adjust_log'] = array_values(array_filter($plan['adjust_log'] ?? [], fn($t) => $t > time() - 86400));
    $plan['adjust_log'][] = time();
    savePlanJson($db, (int) $row['id'], $plan);
    $row['plan'] = json_encode($plan, JSON_UNESCAPED_UNICODE);
    return $row;
}

/**
 * Manual edits: add, update, delete or move a task, or rename a day's focus.
 * @throws InvalidArgumentException
 */
function editStudyPlan(PDO $db, array $row, array $in): array {
    $plan = normalizePlan($row);
    $done = json_decode((string) $row['done'], true) ?: [];
    $op   = (string) ($in['op'] ?? '');
    $dayIndex = function ($v) use ($plan): int {
        $i = (int) $v;
        if ($i < 0 || $i >= count($plan['days'])) throw new InvalidArgumentException('Unknown day');
        return $i;
    };
    $find = function (string $id) use ($plan): array {
        foreach ($plan['days'] as $d => $day) foreach ($day['tasks'] as $t => $task) if ($task['id'] === $id) return [$d, $t];
        throw new InvalidArgumentException('Task not found');
    };

    switch ($op) {
        case 'add':
            $d = $dayIndex($in['day'] ?? -1);
            if (count($plan['days'][$d]['tasks']) >= PLAN_MAX_TASKS_PER_DAY) throw new InvalidArgumentException('A day can have up to ' . PLAN_MAX_TASKS_PER_DAY . ' tasks');
            $task = cleanPlanTask(['title' => $in['title'] ?? '', 'minutes' => $in['minutes'] ?? 30, 'type' => $in['type'] ?? 'custom']);
            if (!$task) throw new InvalidArgumentException('Give the task a name');
            $task['id'] = planTaskId();
            $plan['days'][$d]['tasks'][] = $task;
            $plan['days'][$d]['rest'] = false;
            if ($plan['days'][$d]['focus'] === 'Rest day') $plan['days'][$d]['focus'] = '';
            break;
        case 'update':
            [$d, $t] = $find((string) ($in['task_id'] ?? ''));
            $cur = $plan['days'][$d]['tasks'][$t];
            $upd = cleanPlanTask([
                'id' => $cur['id'],
                'title' => $in['title'] ?? $cur['title'],
                'minutes' => $in['minutes'] ?? $cur['minutes'],
                'type' => $in['type'] ?? $cur['type'],
            ] + array_intersect_key($cur, array_flip(['auto', 'quiz', 'topic', 'count'])));
            if (!$upd) throw new InvalidArgumentException('Give the task a name');
            $plan['days'][$d]['tasks'][$t] = $upd;
            break;
        case 'delete':
            [$d, $t] = $find((string) ($in['task_id'] ?? ''));
            unset($done[$plan['days'][$d]['tasks'][$t]['id']]);
            array_splice($plan['days'][$d]['tasks'], $t, 1);
            break;
        case 'move':
            [$d, $t] = $find((string) ($in['task_id'] ?? ''));
            $to = $dayIndex($in['to_day'] ?? -1);
            if ($to !== $d) {
                if (count($plan['days'][$to]['tasks']) >= PLAN_MAX_TASKS_PER_DAY) throw new InvalidArgumentException('That day is full');
                $task = $plan['days'][$d]['tasks'][$t];
                array_splice($plan['days'][$d]['tasks'], $t, 1);
                $plan['days'][$to]['tasks'][] = $task;
                $plan['days'][$to]['rest'] = false;
                if ($plan['days'][$to]['focus'] === 'Rest day') $plan['days'][$to]['focus'] = '';
            }
            break;
        case 'focus':
            $d = $dayIndex($in['day'] ?? -1);
            $plan['days'][$d]['focus'] = mb_substr(trim((string) ($in['focus'] ?? '')), 0, 60);
            break;
        default:
            throw new InvalidArgumentException('Unknown edit');
    }
    savePlanJson($db, (int) $row['id'], $plan, $done);
    $row['plan'] = json_encode($plan, JSON_UNESCAPED_UNICODE);
    $row['done'] = json_encode((object) $done);
    return $row;
}

/**
 * Topic ideas for the setup screen: weak topics, then topics from the exam's syllabus (topics they haven't marked
 * done first, one subject after another), then recent deck titles.
 */
function planTopicSuggestions(PDO $db, string $uid, array $profile, array $stats): array {
    $list = weakTopicNames($stats, $profile, 8);
    $exam = studentExam($profile);
    $subjects = examSubjects($db, $exam);
    if ($subjects) {
        $done = [];
        try {
            $st = $db->prepare('SELECT topic_key FROM user_topic_notes WHERE user_id = ? AND exam_key = ? AND done_at IS NOT NULL');
            $st->execute([$uid, examSlug($exam)]);
            foreach ($st->fetchAll(PDO::FETCH_COLUMN) as $k) $done[mb_strtolower(preg_replace('/^.*\//', '', (string) $k))] = true;
        } catch (PDOException $e) {}
        // Round-robin across subjects so every section shows up.
        $columns = array_map(fn($s) => $s['topics'] ?: [$s['name']], $subjects);
        for ($i = 0; $i < 6; $i++) {
            foreach ($columns as $topics) {
                if (!isset($topics[$i])) continue;
                if (!isset($done[examSlug($topics[$i], 200)])) $list[] = $topics[$i];
            }
        }
    }
    $st = $db->prepare('SELECT title FROM decks WHERE user_id = ? ORDER BY id DESC LIMIT 12');
    try { $st->execute([$uid]); $list = array_merge($list, $st->fetchAll(PDO::FETCH_COLUMN)); } catch (PDOException $e) {}
    $seen = []; $out = [];
    foreach ($list as $t) {
        $t = mb_substr(trim((string) $t), 0, 60);
        $k = mb_strtolower($t);
        if ($t === '' || isset($seen[$k])) continue;
        $seen[$k] = true; $out[] = $t;
    }
    return array_slice($out, 0, 20);
}
