<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

authenticate();

$input = json_decode(file_get_contents('php://input'), true);
$text  = trim($input['text'] ?? '');
$exam  = $input['exam'] ?? 'General';

if (empty($text)) {
    sendError('text content is required');
}

$apiKey = $_ENV['GEMINI_API_KEY'];
$model  = $_ENV['GEMINI_MODEL'] ?? 'gemini-2.5-flash';
$url    = "https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey";

$prompt = "You are an exam prep assistant for Indian $exam students.
Create 15 flashcards from the following study content.
Return ONLY a valid JSON array — no markdown, no explanation:
[{\"question\": \"...\", \"answer\": \"...\"}]

Content:
$text";

$payload = json_encode([
    'contents' => [['parts' => [['text' => $prompt]]]],
]);

$ch = curl_init($url);
curl_setopt_array($ch, [
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_POST           => true,
    CURLOPT_POSTFIELDS     => $payload,
    CURLOPT_HTTPHEADER     => ['Content-Type: application/json'],
]);
curl_setopt($ch, CURLOPT_TIMEOUT, 60);
$response = curl_exec($ch);
$curlErr  = curl_error($ch);
curl_close($ch);

$result  = json_decode($response ?: '', true);
$rawText = $result['candidates'][0]['content']['parts'][0]['text'] ?? '';

if ($rawText === '') {
    sendError('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'), 422);
}

preg_match('/\[[\s\S]*\]/', $rawText, $matches);
if (empty($matches)) {
    sendError('AI did not return valid flashcards. Try with more content.');
}

$flashcards = json_decode($matches[0], true);
if (!is_array($flashcards)) {
    sendError('Could not parse flashcard JSON from AI response');
}

sendSuccess($flashcards, 'Flashcards generated successfully');
