<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

authenticate();

$input    = json_decode(file_get_contents('php://input'), true);
$question = trim($input['question'] ?? '');
$exam     = $input['exam'] ?? 'General';

if (empty($question)) {
    sendError('question is required');
}

$apiKey = $_ENV['GROQ_API_KEY'];
$url    = 'https://api.groq.com/openai/v1/chat/completions';

$payload = json_encode([
    'model'       => $_ENV['GROQ_MODEL'] ?? 'openai/gpt-oss-20b',
    'reasoning_effort' => 'low',
    'messages'    => [
        [
            'role'    => 'system',
            'content' => "You are a helpful tutor for Indian $exam exam students, replying inside a mobile chat app. Explain concepts clearly and concisely with exam-relevant understanding. Keep answers under 250 words. Write plain text in short paragraphs; for lists use lines starting with '• '. You may use **bold** for key terms. Do not use markdown tables, headings or LaTeX.",
        ],
        [
            'role'    => 'user',
            'content' => $question,
        ],
    ],
    'temperature' => 0.7,
    'max_tokens'  => 1200,
]);

$ch = curl_init($url);
curl_setopt_array($ch, [
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_POST           => true,
    CURLOPT_POSTFIELDS     => $payload,
    CURLOPT_HTTPHEADER     => [
        'Content-Type: application/json',
        "Authorization: Bearer $apiKey",
    ],
]);
curl_setopt($ch, CURLOPT_TIMEOUT, 45);
$response = curl_exec($ch);
$curlErr  = curl_error($ch);
curl_close($ch);

$result = json_decode($response ?: '', true);
$answer = $result['choices'][0]['message']['content'] ?? null;

if ($answer === null) {
    sendError('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'), 422);
}

sendSuccess(['answer' => $answer], 'Doubt solved');
