<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$groupId = (int) ($input['group_id'] ?? 0);
$topic   = trim((string) ($input['topic'] ?? ''));
$exam    = trim((string) ($input['exam'] ?? ''));
$notes   = trim((string) ($input['notes'] ?? ''));
$count   = max(1, min(5, (int) ($input['count'] ?? 1)));

if ($groupId <= 0) sendError('group_id is required');
if ($topic === '' && $notes === '') sendError('Enter a topic or paste study material');

$db = getDB();
assertGroupMember($db, $groupId, $uid);
assertAiQuota($db, $uid, 'quiz', $count);

$groupStmt = $db->prepare('SELECT exam FROM study_groups WHERE id = ?');
$groupStmt->execute([$groupId]);
$groupExam = trim((string) ($groupStmt->fetchColumn() ?: ''));

$aspirant = loadAspirant($db, $uid);
if ($exam === '') $exam = $groupExam !== '' ? $groupExam : ($aspirant['exam'] ?? 'GATE');
$profileBlock = aspirantContext($aspirant, $exam);
$langLine = cardLanguageInstruction($aspirant['language'] ?? 'english');

$systemPrompt = implode("\n", array_filter([
    "You create Telegram-style competitive exam MCQ quizzes for Indian aspirants preparing for $exam.",
    $profileBlock,
    $langLine,
    'Return valid JSON ONLY in the exact shape: {"quizzes":[{"question":"...","options":["...","...","...","..."],"correct_option":0,"explanation":"..."}]}',
    'Rules: exactly 4 concise options per question (under 120 chars each), question under 300 chars, correct_option is integer 0..3, explanation is 1-2 crisp sentences. Plain readable text only (no markdown tables or LaTeX).',
]));

$userParts = ["Create $count high-quality MCQ quiz question(s) for $exam."];
if ($topic !== '') $userParts[] = "Topic: $topic";
if ($notes !== '') $userParts[] = "Study material:\n" . mb_substr($notes, 0, 3000);
$userPrompt = implode("\n\n", $userParts);

try {
    $raw = groqChat([
        ['role' => 'system', 'content' => $systemPrompt],
        ['role' => 'user', 'content' => $userPrompt],
    ], 1600, true, 'low');
} catch (Throwable $e) {
    try {
        $raw = geminiText("$systemPrompt\n\n$userPrompt");
    } catch (Throwable $e2) {
        sendError($e->getMessage(), 422);
    }
}

$decoded = json_decode($raw, true);
if (!is_array($decoded) && preg_match('/\{[\s\S]*\}/', $raw, $m)) {
    $decoded = json_decode($m[0], true);
}
$items = $decoded['quizzes'] ?? (is_array($decoded) && array_is_list($decoded) ? $decoded : []);
if (!is_array($items)) $items = [];

$quizzes = [];
foreach ($items as $q) {
    if (!is_array($q)) continue;
    $question = trim((string) ($q['question'] ?? ''));
    $rawOpts  = $q['options'] ?? [];
    if ($question === '' || !is_array($rawOpts)) continue;

    $opts = [];
    foreach ($rawOpts as $o) {
        $t = trim((string) $o);
        if ($t !== '') $opts[] = mb_substr($t, 0, 200);
    }
    if (count($opts) < 2) continue;
    $opts = array_slice($opts, 0, 6);

    $correct = (int) ($q['correct_option'] ?? 0);
    if ($correct < 0 || $correct >= count($opts)) $correct = 0;

    $quizzes[] = [
        'question'       => mb_substr($question, 0, 500),
        'options'        => $opts,
        'correct_option' => $correct,
        'explanation'    => mb_substr(trim((string) ($q['explanation'] ?? '')), 0, 1000),
    ];
    if (count($quizzes) >= $count) break;
}

if (empty($quizzes)) {
    sendError('Could not generate valid quiz questions. Try a clearer topic.', 422);
}

$quota = recordAiUsage($db, $uid, 'quiz', count($quizzes));
sendSuccess(['quizzes' => $quizzes, 'ai_quota' => $quota], 'Quizzes generated');
