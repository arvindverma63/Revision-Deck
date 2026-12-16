<?php
// AI practice question papers (Pro).
//
// GET  /api/papers/list                → my recent papers (no questions)
// GET  /api/papers/get?id=             → one paper with its questions
// POST /api/papers/generate {title, exam, topics[], count, difficulty, language, marks, negative, minutes, sections,
//                            answer_key, explanations, omr}
//                                      → builds the questions with AI and saves the paper
// POST /api/papers/delete {id}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mcq.php';

const PAPERS_PER_DAY = 10;
const PAPER_MAX_QUESTIONS = 100;

@set_time_limit(200);
$uid = authenticate();
$db  = getDB();
requirePro($db, $uid, 'Question papers');

$action = basename(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH));
$input  = $_SERVER['REQUEST_METHOD'] === 'POST' ? (json_decode(file_get_contents('php://input'), true) ?? []) : [];

$summary = fn(array $r) => [
    'id'             => (int) $r['id'],
    'title'          => $r['title'],
    'exam'           => $r['exam'],
    'question_count' => (int) $r['question_count'],
    'spec'           => json_decode($r['spec'], true) ?: new stdClass(),
    'created_at'     => str_replace(' ', 'T', $r['created_at']) . 'Z',
];
$papersToday = function () use ($db, $uid): int {
    $st = $db->prepare('SELECT COUNT(*) FROM question_papers WHERE user_id = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 1 DAY');
    $st->execute([$uid]);
    return (int) $st->fetchColumn();
};

switch ($action) {
    case 'list':
        $st = $db->prepare('SELECT id, title, exam, spec, question_count, created_at FROM question_papers WHERE user_id = ? ORDER BY id DESC LIMIT 30');
        $st->execute([$uid]);
        sendSuccess([
            'papers'     => array_map($summary, $st->fetchAll()),
            'left_today' => max(0, PAPERS_PER_DAY - $papersToday()),
        ]);

    case 'get':
        $st = $db->prepare('SELECT * FROM question_papers WHERE id = ? AND user_id = ?');
        $st->execute([(int) ($_GET['id'] ?? 0), $uid]);
        $row = $st->fetch();
        if (!$row) sendError('Paper not found', 404);
        sendSuccess($summary($row) + ['questions' => json_decode($row['questions'], true) ?: []]);

    case 'delete':
        $db->prepare('DELETE FROM question_papers WHERE id = ? AND user_id = ?')->execute([(int) ($input['id'] ?? 0), $uid]);
        sendSuccess(['deleted' => true]);

    case 'generate':
        if ($papersToday() >= PAPERS_PER_DAY) {
            sendError('You can make up to ' . PAPERS_PER_DAY . ' papers a day. Your saved papers can be downloaded any time.', 429);
        }
        $profile = loadAspirant($db, $uid);
        if (in_array($input['language'] ?? '', ['english', 'hindi', 'hinglish'], true)) $profile['language'] = $input['language'];
        $exam    = mb_substr(trim((string) ($input['exam'] ?? '')) ?: ($profile['exam'] ?? 'General'), 0, 60);
        $topics  = [];
        foreach ((array) ($input['topics'] ?? []) as $t) {
            $t = mb_substr(trim(preg_replace('/\s+/', ' ', (string) $t)), 0, 80);
            if ($t !== '' && !in_array(mb_strtolower($t), array_map('mb_strtolower', $topics), true)) $topics[] = $t;
            if (count($topics) >= 10) break;
        }
        $count      = max(5, min(PAPER_MAX_QUESTIONS, (int) ($input['count'] ?? 25)));
        $difficulty = in_array($input['difficulty'] ?? '', ['easy', 'mixed', 'hard'], true) ? $input['difficulty'] : 'mixed';
        $marks      = in_array((float) ($input['marks'] ?? 1), [1.0, 2.0, 4.0], true) ? (float) $input['marks'] : 1.0;
        $negative   = in_array((float) ($input['negative'] ?? 0), [0.0, 0.25, 0.33, 0.5], true) ? (float) $input['negative'] : 0.0;
        $minutes    = max(5, min(240, (int) ($input['minutes'] ?? 0) ?: (int) ceil($count * 1.2)));
        $title      = mb_substr(trim((string) ($input['title'] ?? '')), 0, 120) ?: "$exam Practice Paper";

        $level = match ($difficulty) {
            'easy'  => 'Keep questions easy to moderate: direct concepts and well-known facts, good for revision.',
            'hard'  => 'Make questions hard, at or above the real exam level: multi-step reasoning, tricky options, close distractors.',
            default => 'Mix difficulty like the real paper: about 30% easy, 50% moderate, 20% hard.',
        };
        try {
            $questions = generateMcqs($profile, $exam, $topics ? implode(', ', $topics) : "full $exam syllabus", '', $count, $topics,
                "This is a printed practice question paper. $level Every question must stand on its own on paper "
                . '(no "as shown in the figure", no references to other questions). Give 4 options each. '
                . 'For topic, use the broad syllabus section (at most 8 names across the paper, spelled identically). '
                . 'Write a short, clear explanation for the answer key.');
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        if (count($questions) < min(5, $count)) sendError('Could not prepare enough questions. Please try again.', 422);

        $spec = [
            'difficulty'   => $difficulty,
            'topics'       => $topics,
            'marks'        => $marks,
            'negative'     => $negative,
            'minutes'      => $minutes,
            'sections'     => !empty($input['sections']),
            'answer_key'   => ($input['answer_key'] ?? true) !== false,
            'explanations' => ($input['explanations'] ?? true) !== false,
            'omr'          => !empty($input['omr']),
            'language'     => $profile['language'] ?? 'english',
        ];
        $db->prepare(
            'INSERT INTO question_papers (user_id, title, exam, spec, questions, question_count, created_at)
             VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
        )->execute([$uid, $title, $exam, json_encode($spec), json_encode($questions, JSON_UNESCAPED_UNICODE), count($questions)]);
        $st = $db->prepare('SELECT * FROM question_papers WHERE id = ?');
        $st->execute([(int) $db->lastInsertId()]);
        $row = $st->fetch();
        sendSuccess($summary($row) + ['questions' => $questions, 'left_today' => max(0, PAPERS_PER_DAY - $papersToday())], 'Paper ready');
}

sendError('Not found', 404);
