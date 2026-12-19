<?php
// Exam syllabus with AI notes for every topic.
//
// GET  /api/syllabus/get?exam=                        → syllabus for the exam (AI-generated once per exam and shared),
//                                                     plus this student's progress and which notes are ready
// GET  /api/syllabus/notes?exam=&topic_key=         → notes for one topic: the student's customised version if any,
//                                                     else the shared notes (AI-generated on first request, per language)
// POST /api/syllabus/customize {exam, topic_key, instruction} → AI rewrites the notes as asked; saved for this student
// POST /api/syllabus/ask {topic_key, message, intent?: auto|answer|add|rewrite, history?} -> answer or updated notes
//      (a request for a test returns intent=test and the app opens the test setup)
// POST /api/syllabus/append {topic_key, text, heading?} | /save {topic_key, content} (undo)
// POST /api/syllabus/test {topic_key, count 5-25, difficulty easy|medium|hard|mixed, focus?} -> MCQs
// POST /api/syllabus/reset {exam, topic_key}        → back to the shared notes
// POST /api/syllabus/progress {exam, topic_key, done}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/exam_blueprints.php';
require_once __DIR__ . '/../../utils/ai_chat.php';
require_once __DIR__ . '/../../utils/mcq.php';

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

if ($action === 'get') {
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
$respond = function (?string $content, bool $custom, ?string $instruction, array $extra = []) use ($db, $uid, $examKey, $topicKey, $subject, $topic) {
    $row = progressRow($db, $uid, $examKey, $topicKey);
    sendSuccess(['topic_key' => $topicKey, 'subject' => $subject, 'topic' => $topic, 'content' => $content,
        'custom' => $custom, 'instruction' => $instruction, 'done' => !empty($row['done_at'])] + $extra);
};
/** The student's notes for this topic: their own version if they have one, else the shared notes. */
$currentNotes = function () use ($db, $uid, $examKey, $topicKey, $lang): ?string {
    $row = progressRow($db, $uid, $examKey, $topicKey);
    return ($row['content'] ?? null) ?? sharedNotes($db, $examKey, $topicKey, $lang);
};
$saveCustom = function (string $notes, string $instruction) use ($db, $uid, $examKey, $topicKey): void {
    $db->prepare('INSERT INTO user_topic_notes (user_id, exam_key, topic_key, content, instruction, updated_at)
                  VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())
                  ON DUPLICATE KEY UPDATE content = VALUES(content), instruction = VALUES(instruction), updated_at = UTC_TIMESTAMP()')
       ->execute([$uid, $examKey, $topicKey, $notes, mb_substr($instruction, 0, 300)]);
};
$langFor = fn(string $text) => preg_match('/\b(hindi)\b|हिंदी|हिन्दी/iu', $text) ? 'hindi'
    : (preg_match('/hinglish/i', $text) ? 'hinglish' : (preg_match('/\benglish\b/i', $text) ? 'english' : $lang));

/** Whole-notes rewrite (shorter, easier, another language, restructure ...). @throws RuntimeException */
$rewrite = function (string $current, string $instruction) use ($exam, $topic, $subject, $langFor): string {
    return trim(deepAnswer([
        ['role' => 'system', 'content' => "You edit study notes for an Indian $exam aspirant. You return the complete updated notes only, with no preface."],
        ['role' => 'user', 'content' => "Topic: $topic ($subject), exam: $exam.\nStudent's request: $instruction\n\n"
            . "Rewrite the notes below to do exactly what the student asked. Keep everything accurate, keep useful content unless "
            . "asked to remove it, and keep the '## Section' structure (you may add or rename sections).\n"
            . NOTES_FORMAT . "\n" . NOTES_ACCURACY . "\n" . languageInstruction($langFor($instruction))
            . "\n\nCURRENT NOTES:\n" . mb_substr($current, 0, 14000)],
    ], 8000));
};

/** New sections only, appended to the notes (faster and safer than rewriting everything). @throws RuntimeException */
$addition = function (string $current, string $request) use ($exam, $topic, $subject, $langFor): string {
    return trim(deepAnswer([
        ['role' => 'system', 'content' => "You add to study notes for an Indian $exam aspirant. You return only the new content, with no preface."],
        ['role' => 'user', 'content' => "Topic: $topic ($subject), exam: $exam.\nThe student wants this added to their notes: $request\n\n"
            . "Write ONLY the new material as one or more blocks starting with '## Section name'. Do not repeat what the notes "
            . "already say. Exam-level, specific, accurate.\n" . NOTES_FORMAT . "\n" . NOTES_ACCURACY . "\n"
            . languageInstruction($langFor($request)) . "\n\nCURRENT NOTES (for context):\n" . mb_substr($current, 0, 10000)],
    ], 5000));
};

switch ($action) {
    case 'notes': {
        $row = progressRow($db, $uid, $examKey, $topicKey);
        if ($row && $row['content'] !== null) $respond($row['content'], true, $row['instruction']);
        $notes = sharedNotes($db, $examKey, $topicKey, $lang);
        if ($notes === null) {
            assertAiQuota($db, $uid, 'chat');
            unset($GLOBALS['AI_USER_PRO']); // shared notes are read by every student: always the best model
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

    // Free-form request from the topic's AI box. intent: auto (default) | answer | add | rewrite.
    // Asking for a test returns intent=test so the app opens the test setup.
    case 'customize':
    case 'ask': {
        $message = mb_substr(trim((string) ($input['message'] ?? $input['instruction'] ?? '')), 0, 600);
        if (mb_strlen($message) < 2) sendError('Type what you want the AI to do.');
        $intent = (string) ($input['intent'] ?? ($action === 'customize' ? 'rewrite' : 'auto'));
        if ($intent === 'auto') {
            $intent = match (true) {
                (bool) preg_match('/\b(test|quiz|mcqs?|mock|test me|quiz me)\b|टेस्ट|परीक्षा लो/iu', $message) => 'test',
                (bool) preg_match('/\b(rewrite|re-write|shorter|shorten|short notes|simplif\w*|easier|easy (language|way|words)|simple (language|words)|'
                    . 'summari[sz]e|summary|translate|in (hindi|hinglish|english)|restructure|reorganis\w*|remove|delete|one[- ]liners?|'
                    . 'bullet points|make it)\b|आसान|सरल|छोटा|हिंदी में/iu', $message) => 'rewrite',
                (bool) preg_match('/\b(add|include|append|also cover|more (examples?|questions?|content|details?|points?|facts?)|expand|extend|'
                    . 'elaborate|write about|notes on)\b|जोड़|और (उदाहरण|प्रश्न)/iu', $message) => 'add',
                default => 'answer',
            };
        }
        if ($intent === 'test') sendSuccess(['intent' => 'test', 'topic_key' => $topicKey]);

        $current = $currentNotes();
        if ($current === null) sendError('Open the notes first.');
        assertAiQuota($db, $uid, 'chat');
        try {
            if ($intent === 'answer') {
                $history = [];
                foreach (array_slice(is_array($input['history'] ?? null) ? $input['history'] : [], -6) as $h) {
                    $c = mb_substr(trim((string) ($h['content'] ?? '')), 0, 1500);
                    if ($c !== '') $history[] = ['role' => ($h['role'] ?? '') === 'assistant' ? 'assistant' : 'user', 'content' => $c];
                }
                $deep = wantsDeepAnswer($message);
                $messages = [['role' => 'system', 'content' => tutorSystemPrompt($profile, $exam, $deep)
                    . "\nThe student is studying the topic \"$topic\" ($subject). Their notes are below; use them as context but "
                    . "answer fully from your own knowledge too.\nNOTES:\n" . mb_substr($current, 0, 8000)], ...$history,
                    ['role' => 'user', 'content' => $message]];
                $reply = $deep ? deepAnswer($messages, 8000) : groqChat($messages, 2000, false, 'medium');
                recordAiUsage($db, $uid, 'chat');
                sendSuccess(['intent' => 'answer', 'topic_key' => $topicKey, 'reply' => trim($reply)]);
            }
            $notes = $intent === 'add'
                ? rtrim($current) . "\n\n" . $addition($current, $message)
                : $rewrite($current, $message);
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        if (mb_strlen($notes) < 100) sendError('The AI could not update these notes. Please try again.', 422);
        $saveCustom($notes, $message);
        recordAiUsage($db, $uid, 'chat');
        $respond($notes, true, $message, ['intent' => $intent === 'add' ? 'add' : 'rewrite']);
    }

    // Adds an AI answer from the topic chat to the notes, under its own heading.
    case 'append': {
        $text = trim(mb_substr((string) ($input['text'] ?? ''), 0, 12000));
        $heading = trim(mb_substr(preg_replace('/\s+/', ' ', (string) ($input['heading'] ?? '')), 0, 80)) ?: 'From my AI chat';
        if (mb_strlen($text) < 10) sendError('Nothing to add.');
        $notes = rtrim($currentNotes() ?? '') . "\n\n## " . $heading . "\n" . $text;
        $saveCustom($notes, 'Added: ' . $heading);
        $respond($notes, true, 'Added: ' . $heading);
    }

    // Undo: puts back an earlier version of the student's notes.
    case 'save': {
        $content = trim(mb_substr((string) ($input['content'] ?? ''), 0, 60000));
        if (mb_strlen($content) < 50) sendError('Nothing to save.');
        $note = mb_substr((string) ($input['instruction'] ?? 'Restored'), 0, 300);
        $saveCustom($content, $note);
        $respond($content, true, $note);
    }

    // Practice test on this topic: MCQs at the chosen difficulty, built around the student's notes.
    case 'test': {
        $count = max(5, min(25, (int) ($input['count'] ?? 10)));
        $difficulty = in_array($input['difficulty'] ?? '', ['easy', 'medium', 'hard', 'mixed'], true) ? $input['difficulty'] : 'medium';
        $focus = mb_substr(trim((string) ($input['focus'] ?? '')), 0, 300);
        assertAiQuota($db, $uid, 'quiz');
        $level = ['easy' => 'easy: direct concept and fact questions', 'medium' => "medium: the standard level of $exam",
            'hard' => "hard: the toughest level asked in $exam, with close options, multi-step reasoning and common traps",
            'mixed' => 'a mix of easy, medium and hard'][$difficulty];
        try {
            $qs = generateMcqs($profile, $exam, $topic, mb_substr($currentNotes() ?? '', 0, 6000), $count, $points,
                "Every question must be about \"$topic\" ($subject). Difficulty: $level."
                . ($focus !== '' ? " The student asked: $focus." : '')
                . ' Solve each question yourself before writing it; exactly one option must be correct.');
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        recordAiUsage($db, $uid, 'quiz');
        sendSuccess(['topic_key' => $topicKey, 'topic' => $topic, 'difficulty' => $difficulty, 'questions' => $qs]);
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
