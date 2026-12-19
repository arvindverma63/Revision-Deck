<?php
// Exam syllabus with AI notes for every topic.
//
// GET  /api/syllabus?exam=                          → syllabus for the exam (AI-generated once per exam and shared),
//                                                     plus this student's progress and which notes are ready
// GET  /api/syllabus/notes?exam=&topic_key=         → notes for one topic: the student's customised version if any,
//                                                     else the shared notes (AI-generated on first request, per language)
// POST /api/syllabus/customize {exam, topic_key, instruction} → AI rewrites the notes as asked; saved for this student
// POST /api/syllabus/reset {exam, topic_key}        → back to the shared notes
// POST /api/syllabus/progress {exam, topic_key, done}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/exam_blueprints.php';

@set_time_limit(180);
$uid     = authenticate();
$db      = getDB();
$action  = basename(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH));
$input   = $_SERVER['REQUEST_METHOD'] === 'POST' ? (json_decode(file_get_contents('php://input'), true) ?? []) : $_GET;
$profile = loadAspirant($db, $uid);
$lang    = in_array($profile['language'] ?? '', AI_LANGUAGES, true) ? $profile['language'] : 'english';

$exam = mb_substr(trim((string) ($input['exam'] ?? '')), 0, 100);
if ($exam === '') {
    $exam = trim((string) ($profile['exam'] ?? ''));
    if (!empty($profile['branch']) && stripos($exam, (string) $profile['branch']) === false) $exam .= ' ' . $profile['branch'];
}
if ($exam === '' || strcasecmp($exam, 'other') === 0) sendError('Choose your exam in your profile first.');
$examKey = slugKey($exam, 80);

function slugKey(string $s, int $max): string {
    $k = trim(preg_replace('/[^a-z0-9\p{L}]+/u', '-', mb_strtolower($s)), '-');
    return mb_substr($k !== '' ? $k : 'x', 0, $max);
}

/** Cached syllabus, or null. */
function findSyllabus(PDO $db, string $key): ?array {
    $st = $db->prepare('SELECT syllabus FROM exam_syllabi WHERE exam_key = ?');
    $st->execute([$key]);
    $raw = $st->fetchColumn();
    return $raw ? (json_decode($raw, true) ?: null) : null;
}

/** Asks the AI for the exam's syllabus and normalises it. @throws RuntimeException */
function generateSyllabus(string $exam): array {
    $prompt = "Write the complete, current syllabus and exam pattern for the Indian exam \"$exam\", as published in its latest "
        . "official notification. If the name is ambiguous, choose the most common exam aspirants mean by it "
        . "(for example 'UP Police' means UP Police Constable, conducted by UPPRPB) and say so in full_name.\n"
        . "Return JSON only, in exactly this shape:\n"
        . '{"full_name":"...","conducted_by":"...","pattern":["one line per stage or paper: questions, marks, time, negative marking"],'
        . '"subjects":[{"name":"...","weight":"e.g. 38 questions / 76 marks, or empty","topics":[{"name":"...","points":["sub-topic", "..."]}]}],'
        . '"tips":["3-5 short, specific preparation tips for this exam"]}' . "\n"
        . "Rules: cover every subject or paper in the syllabus (usually 3-10). Give each subject all its syllabus topics "
        . "(usually 4-16), each with 2-8 sub-topic points. Use the official topic names, short and clear, in English. "
        . "If you are not sure of an exact number, write it as approximate. Do not invent subjects that are not in the syllabus.";
    $bp = examBlueprint($exam);
    if ($bp) {
        // Checked structure: the AI only lists topics inside these exact sections.
        $prompt = "Write the complete syllabus topics for the Indian exam \"{$bp['name']}\" ({$bp['body']}).\n"
            . "Its official pattern (checked, do not change): " . implode('; ', $bp['pattern']) . ".\n"
            . "Use EXACTLY these subjects, in this order, with these names: " . implode(' | ', array_keys($bp['sections'])) . ".\n"
            . "For each subject list all the topics the official syllabus covers (usually 5-16), each with 2-8 sub-topic points, "
            . "at the depth of this exam. Return JSON only: "
            . '{"subjects":[{"name":"...","topics":[{"name":"...","points":["..."]}]}],"tips":["3-5 short, specific preparation tips"]}';
    }    $system = 'You are an expert on Indian competitive and government recruitment exams. Accuracy matters more than anything: '
        . 'students plan their preparation on your answer. You reply with one valid JSON object only, no other text.';
    // Search-grounded first, so the pattern and sections match the latest official notification; Groq if that fails.
    try {
        $raw = geminiGrounded($system, $prompt . "\nSearch for the latest official notification and syllabus before answering.", 55);
    } catch (RuntimeException $e) {
        $raw = groqDeep([['role' => 'system', 'content' => $system], ['role' => 'user', 'content' => $prompt]], 16000, true, 'medium');
    }
    $d = json_decode($raw, true);
    if (!is_array($d) && preg_match('/\{[\s\S]*\}/', $raw, $m)) $d = json_decode($m[0], true);
    if (!is_array($d) || empty($d['subjects']) || !is_array($d['subjects'])) throw new RuntimeException('Could not build the syllabus. Please try again.');

    if ($bp) {
        // Keep the checked names, body, pattern and weights; take only topics and tips from the AI.
        $byName = [];
        foreach ($d['subjects'] as $s) $byName[mb_strtolower(trim((string) ($s['name'] ?? '')))] = $s;
        $subjects = [];
        foreach ($bp['sections'] as $name => $weight) {
            $s = $byName[mb_strtolower($name)] ?? null;
            if (!$s) foreach ($d['subjects'] as $cand) if (str_contains(mb_strtolower((string) ($cand['name'] ?? '')), mb_strtolower(strtok($name, ' &,(')))) { $s = $cand; break; }
            $subjects[] = ['name' => $name, 'weight' => $weight, 'topics' => $s['topics'] ?? []];
        }
        $d = ['full_name' => $bp['name'], 'conducted_by' => $bp['body'], 'pattern' => $bp['pattern'], 'tips' => $d['tips'] ?? [], 'subjects' => $subjects];
    }    $str = fn($v, $n) => mb_substr(trim((string) $v), 0, $n);
    $out = [
        'full_name'    => $str($d['full_name'] ?? $exam, 160) ?: $exam,
        'conducted_by' => $str($d['conducted_by'] ?? '', 160),
        'pattern'      => array_values(array_filter(array_map(fn($x) => $str($x, 300), array_slice((array) ($d['pattern'] ?? []), 0, 12)))),
        'tips'         => array_values(array_filter(array_map(fn($x) => $str($x, 300), array_slice((array) ($d['tips'] ?? []), 0, 6)))),
        'subjects'     => [],
        'verified'     => (bool) $bp,
    ];
    $seen = [];
    foreach (array_slice($d['subjects'], 0, 14) as $s) {
        $name = $str($s['name'] ?? '', 120);
        if ($name === '' || empty($s['topics']) || !is_array($s['topics'])) continue;
        $topics = [];
        foreach (array_slice($s['topics'], 0, 24) as $t) {
            $tn = $str(is_array($t) ? ($t['name'] ?? '') : $t, 200);
            if ($tn === '') continue;
            $key = slugKey($name, 60) . '/' . slugKey($tn, 96);
            if (isset($seen[$key])) continue;
            $seen[$key] = true;
            $topics[] = ['key' => $key, 'name' => $tn,
                'points' => is_array($t) ? array_values(array_filter(array_map(fn($x) => $str($x, 160), array_slice((array) ($t['points'] ?? []), 0, 10)))) : []];
        }
        if ($topics) $out['subjects'][] = ['name' => $name, 'weight' => $str($s['weight'] ?? '', 80), 'topics' => $topics];
    }
    if (!$out['subjects']) throw new RuntimeException('Could not build the syllabus. Please try again.');
    return $out;
}

/** [subject, topic, points] for a topic key, or sends 404. */
function topicOf(array $syl, string $key): array {
    foreach ($syl['subjects'] as $s) foreach ($s['topics'] as $t) {
        if ($t['key'] === $key) return [$s['name'], $t['name'], $t['points']];
    }
    sendError('Topic not found in this syllabus', 404);
}

const NOTES_FORMAT = "Format (plain text, no markdown tables, HTML or LaTeX): start each section with a line '## Section name'. "
    . "Use lines starting with '• ' for points and '1. ' for numbered items, **bold** for key terms, formulae in plain text "
    . "like v = u + at. Sections, in order: ## Overview, ## Key concepts, ## Important facts & formulae, "
    . "## How it is asked in the exam, ## Common mistakes & traps, ## Memory tricks, ## Quick revision (8-10 one-line points), "
    . "## Practice questions (6 exam-level questions, each followed by 'Answer:' and a one-line 'Why:').";

const NOTES_ACCURACY = "Accuracy rules (most important): never invent events, schemes, people, dates, numbers or results. "
    . "Include a specific fact only if you are certain it is correct. If the topic is current affairs or changes often, "
    . "do not list recent events: explain which categories of news to track, how they are asked, and the stable background "
    . "facts (constitutional bodies, permanent indices, fixed days, standard schemes), and tell the student to use the daily "
    . "current-affairs quiz for the latest news. Do not quote figures that change from year to year (index levels, growth "
    . "or inflation rates, market shares, budget targets, rankings); describe them in words instead. Prefer stable, "
    . "textbook-verified facts.";;

/** Draft, then a fact-checking pass. Notes are shared, so this runs once per topic and language. @throws RuntimeException */
function generateNotes(string $exam, string $subject, string $topic, array $points, string $lang, array $syl): string {
    $pattern = $syl['pattern'] ? 'Exam pattern: ' . implode('; ', $syl['pattern']) . ".\n" : '';
    $msg = "Write complete, exam-ready study notes for the topic \"$topic\" (subject: $subject) for the $exam exam.\n" . $pattern
        . ($points ? 'Cover these syllabus points: ' . implode('; ', $points) . "\n" : '')
        . "Go to the depth and difficulty that $exam actually tests, with specific facts, examples and the points examiners "
        . "like to ask. Not a basic introduction. Describe question types only in the formats this exam uses. 700-1200 words.\n"
        . NOTES_FORMAT . "\n" . NOTES_ACCURACY . "\n" . languageInstruction($lang);
    $system = "You are a top teacher who writes concise, accurate revision notes for Indian $exam aspirants.";
    // Search-grounded Gemini is the most reliable on facts; Groq plus a fact-checking pass is the fallback.
    try {
        $g = trim(geminiGrounded($system, $msg . "\nVerify facts with search where needed. Return only the notes.", 45));
        if (mb_strlen($g) > 1500) return $g;
    } catch (RuntimeException $e) {
        // Fall through to Groq.
    }    $draft = trim(groqDeep([
        ['role' => 'system', 'content' => $system],
        ['role' => 'user', 'content' => $msg],
    ], 5000));
    try {
        $checked = trim(groqDeep([
            ['role' => 'system', 'content' => 'You are a strict fact-checker for exam study notes. You return the corrected notes only, with no preface or comments.'],
            ['role' => 'user', 'content' => "Fact-check these $exam notes on \"$topic\". Fix every wrong fact, number, name or definition. "
                . "Delete any statement you are not fully sure is correct, any invented event or scheme, and any year-specific figure. "
                . "Check every practice question has exactly one correct answer and that the stated answer is right. "
                . "Keep the same structure, language and length otherwise.\n\nNOTES:\n$draft"],
        ], 6000, false, 'high'));
        if (mb_strlen($checked) > mb_strlen($draft) * 0.6) return $checked;
    } catch (RuntimeException $e) {
        // Keep the draft if the check fails.
    }
    return $draft;
}
function progressRow(PDO $db, string $uid, string $examKey, string $topicKey): ?array {
    $st = $db->prepare('SELECT content, instruction, done_at, updated_at FROM user_topic_notes WHERE user_id = ? AND exam_key = ? AND topic_key = ?');
    $st->execute([$uid, $examKey, $topicKey]);
    return $st->fetch() ?: null;
}

function sharedNotes(PDO $db, string $examKey, string $topicKey, string $lang): ?string {
    $st = $db->prepare('SELECT content FROM syllabus_notes WHERE exam_key = ? AND topic_key = ? AND language = ?');
    $st->execute([$examKey, $topicKey, $lang]);
    return $st->fetchColumn() ?: null;
}

// ---- Syllabus ---------------------------------------------------------------------------------------------------
$syl = findSyllabus($db, $examKey);
if (!$syl) {
    // Shared across students, so the first one for an exam waits ~20-40 s and everyone after gets it instantly.
    try {
        $syl = generateSyllabus($exam);
    } catch (RuntimeException $e) {
        sendError($e->getMessage(), 422);
    }
    $db->prepare('INSERT IGNORE INTO exam_syllabi (exam_key, exam, syllabus, created_at, updated_at) VALUES (?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())')
       ->execute([$examKey, $exam, json_encode($syl, JSON_UNESCAPED_UNICODE)]);
    $syl = findSyllabus($db, $examKey) ?? $syl;
}

if ($action === 'syllabus') {
    $st = $db->prepare('SELECT topic_key, done_at IS NOT NULL AS done, content IS NOT NULL AS custom FROM user_topic_notes WHERE user_id = ? AND exam_key = ?');
    $st->execute([$uid, $examKey]);
    $progress = [];
    foreach ($st->fetchAll() as $r) $progress[$r['topic_key']] = ['done' => (bool) $r['done'], 'custom' => (bool) $r['custom']];
    $st = $db->prepare('SELECT topic_key FROM syllabus_notes WHERE exam_key = ? AND language = ?');
    $st->execute([$examKey, $lang]);
    sendSuccess(['exam' => $exam, 'exam_key' => $examKey, 'language' => $lang, 'syllabus' => $syl,
        'progress' => (object) $progress, 'ready' => $st->fetchAll(PDO::FETCH_COLUMN)]);
}

$topicKey = mb_substr(trim((string) ($input['topic_key'] ?? '')), 0, 160);
[$subject, $topic, $points] = topicOf($syl, $topicKey);
$respond = function (?string $content, bool $custom, ?string $instruction) use ($db, $uid, $examKey, $topicKey, $subject, $topic) {
    $row = progressRow($db, $uid, $examKey, $topicKey);
    sendSuccess(['topic_key' => $topicKey, 'subject' => $subject, 'topic' => $topic, 'content' => $content,
        'custom' => $custom, 'instruction' => $instruction, 'done' => !empty($row['done_at'])]);
};

switch ($action) {
    case 'notes': {
        $row = progressRow($db, $uid, $examKey, $topicKey);
        if ($row && $row['content'] !== null) $respond($row['content'], true, $row['instruction']);
        $notes = sharedNotes($db, $examKey, $topicKey, $lang);
        if ($notes === null) {
            assertAiQuota($db, $uid, 'chat');
            try {
                $notes = generateNotes($exam, $subject, $topic, $points, $lang, $syl);
            } catch (RuntimeException $e) {
                sendError($e->getMessage(), 422);
            }
            $db->prepare('INSERT IGNORE INTO syllabus_notes (exam_key, topic_key, language, subject, topic, content, created_at)
                          VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())')->execute([$examKey, $topicKey, $lang, $subject, $topic, $notes]);
            recordAiUsage($db, $uid, 'chat');
        }
        $respond($notes, false, null);
    }
    case 'customize': {
        $instruction = mb_substr(trim((string) ($input['instruction'] ?? '')), 0, 300);
        if (mb_strlen($instruction) < 3) sendError('Tell the AI how to change the notes.');
        $row = progressRow($db, $uid, $examKey, $topicKey);
        $current = ($row['content'] ?? null) ?? sharedNotes($db, $examKey, $topicKey, $lang);
        if ($current === null) sendError('Open the notes first.');
        assertAiQuota($db, $uid, 'chat');
        try {
            $notes = trim(deepAnswer([
                ['role' => 'system', 'content' => "You edit study notes for an Indian $exam aspirant. You return the complete updated notes only, with no preface."],
                ['role' => 'user', 'content' => "Topic: $topic ($subject), exam: $exam.\nStudent's request: $instruction\n\n"
                    . "Rewrite the notes below to do exactly what the student asked. Keep everything accurate and exam-level, keep "
                    . "useful content unless asked to remove it, and keep the '## Section' structure (you may add or rename sections).\n"
                    . NOTES_FORMAT . "\n" . NOTES_ACCURACY . "\n" . languageInstruction(preg_match('/\b(hindi|हिंदी)\b/iu', $instruction) ? 'hindi'
                        : (preg_match('/hinglish/i', $instruction) ? 'hinglish' : (preg_match('/\benglish\b/i', $instruction) ? 'english' : $lang)))
                    . "\n\nCURRENT NOTES:\n" . mb_substr($current, 0, 14000)],
            ], 8000));
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        if (mb_strlen($notes) < 100) sendError('The AI could not update these notes. Please try again.', 422);
        $db->prepare('INSERT INTO user_topic_notes (user_id, exam_key, topic_key, content, instruction, updated_at)
                      VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())
                      ON DUPLICATE KEY UPDATE content = VALUES(content), instruction = VALUES(instruction), updated_at = UTC_TIMESTAMP()')
           ->execute([$uid, $examKey, $topicKey, $notes, $instruction]);
        recordAiUsage($db, $uid, 'chat');
        $respond($notes, true, $instruction);
    }
    case 'reset': {
        $db->prepare('UPDATE user_topic_notes SET content = NULL, instruction = NULL, updated_at = UTC_TIMESTAMP()
                      WHERE user_id = ? AND exam_key = ? AND topic_key = ?')->execute([$uid, $examKey, $topicKey]);
        $respond(sharedNotes($db, $examKey, $topicKey, $lang), false, null);
    }
    case 'progress': {
        $done = !empty($input['done']);
        $db->prepare('INSERT INTO user_topic_notes (user_id, exam_key, topic_key, done_at, updated_at)
                      VALUES (?, ?, ?, ' . ($done ? 'UTC_TIMESTAMP()' : 'NULL') . ', UTC_TIMESTAMP())
                      ON DUPLICATE KEY UPDATE done_at = ' . ($done ? 'UTC_TIMESTAMP()' : 'NULL') . ', updated_at = UTC_TIMESTAMP()')
           ->execute([$uid, $examKey, $topicKey]);
        sendSuccess(['topic_key' => $topicKey, 'done' => $done]);
    }
}
sendError('Not found', 404);
