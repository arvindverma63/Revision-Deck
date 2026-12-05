<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';

$uid = authenticate();

$input    = json_decode(file_get_contents('php://input'), true) ?? [];
$question = trim($input['question'] ?? '');
$history  = is_array($input['history'] ?? null) ? $input['history'] : [];

if ($question === '') {
    sendError('question is required');
}

$profile = loadAspirant(getDB(), $uid);
$exam    = trim($input['exam'] ?? '') ?: ($profile['exam'] ?? 'General');
$context = aspirantContext($profile, $exam);

$system = "You are a friendly, expert tutor for Indian $exam exam aspirants, replying inside a mobile chat app.\n"
    . "Personalise explanations to the student below: connect topics to their exam, go slower on their weak subjects, "
    . "and suggest next steps that fit their stage and daily study time.\n"
    . ($context !== '' ? "$context\n" : '')
    . languageInstruction($profile['language'] ?? 'english') . "\n"
    . "Formatting rules: plain text in short paragraphs, under 250 words unless asked for a plan or quiz. "
    . "Use lines starting with '• ' for lists and '1. ' for steps. Use **bold** only for key terms. "
    . "Never use markdown tables, headings, HTML tags or LaTeX.";

$messages = [['role' => 'system', 'content' => $system]];
foreach (array_slice($history, -6) as $turn) {
    $role    = ($turn['role'] ?? '') === 'assistant' ? 'assistant' : 'user';
    $content = mb_substr(trim((string) ($turn['content'] ?? '')), 0, 2000);
    if ($content !== '') $messages[] = ['role' => $role, 'content' => $content];
}
$messages[] = ['role' => 'user', 'content' => $question];

try {
    $answer = groqChat($messages, 1500);
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

sendSuccess(['answer' => $answer], 'Doubt solved');
