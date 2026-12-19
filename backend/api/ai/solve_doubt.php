<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_chat.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid = authenticate();

$input    = json_decode(file_get_contents('php://input'), true) ?? [];
$question = trim($input['question'] ?? '');
$display  = mb_substr(trim((string) ($input['display'] ?? '')), 0, 300) ?: null;
$chatId   = (int) ($input['chat_id'] ?? 0);

if ($question === '') {
    sendError('question is required');
}

$db      = getDB();
assertAiQuota($db, $uid, 'chat');
$profile = loadAspirant($db, $uid);
$exam    = trim($input['exam'] ?? '') ?: ($profile['exam'] ?? 'General');

[$history, $hasChats] = loadTutorHistory($db, $uid, $chatId, $input['history'] ?? null);

$messages = [['role' => 'system', 'content' => tutorSystemPrompt($profile, $exam, $deep = wantsDeepAnswer($question ?? ''))], ...historyMessages($history)];
$messages[] = ['role' => 'user', 'content' => $question];

try {
    // Exam-level requests get the larger model and a bigger budget; quick doubts stay fast.
    $answer = $deep ? deepAnswer($messages, 8000) : groqChat($messages, 1800, false, 'medium');
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

$topic = null;
if ($hasChats) {
    [$chatId, $topic] = saveTutorTurn($db, $uid, $chatId, $exam, $question, $display, $answer, $display ?? $question);
}

$quota = recordAiUsage($db, $uid, 'chat');
sendSuccess(['answer' => $answer, 'chat_id' => $chatId ?: null, 'topic' => $topic, 'ai_quota' => $quota], 'Doubt solved');
