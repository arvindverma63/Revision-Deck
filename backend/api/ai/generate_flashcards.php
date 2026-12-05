<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';

$uid = authenticate();

$input = json_decode(file_get_contents('php://input'), true) ?? [];
$text  = trim($input['text'] ?? '');
$topic = trim($input['topic'] ?? '');
$count = max(5, min(20, (int) ($input['count'] ?? 15)));

if ($text === '' && $topic === '') {
    sendError('Provide study notes or a topic');
}

$profile = loadAspirant(getDB(), $uid);
$exam    = trim($input['exam'] ?? '') ?: ($profile['exam'] ?? 'General');
$context = aspirantContext($profile, $exam);

$source = $text !== ''
    ? "Create $count flashcards from the following study content.\n\nContent:\n" . mb_substr($text, 0, 12000)
    : "Create $count flashcards that cover the most exam-relevant concepts of this topic: $topic";

$prompt = "You are an exam prep assistant for Indian $exam aspirants.\n"
    . ($context !== '' ? "$context\nMatch the difficulty to this student's level and stage.\n" : '')
    . "$source\n\n"
    . 'Keep each question focused and each answer under 60 words. Plain text only (no markdown, HTML or LaTeX). '
    . 'Return ONLY JSON in this exact shape: {"cards": [{"question": "...", "answer": "..."}]}';

$cards = [];
$lastError = 'AI did not return valid flashcards. Try with more content.';

try {
    $cards = parseFlashcards(geminiText($prompt));
} catch (RuntimeException $e) {
    $lastError = $e->getMessage();
}

if (!$cards) {
    try {
        $cards = parseFlashcards(groqChat([
            ['role' => 'system', 'content' => 'You output only valid JSON.'],
            ['role' => 'user', 'content' => $prompt],
        ], 3000, true));
    } catch (RuntimeException $e) {
        $lastError = $e->getMessage();
    }
}

if (!$cards) {
    sendError($lastError, 422);
}

sendSuccess(array_slice($cards, 0, $count), 'Flashcards generated successfully');
