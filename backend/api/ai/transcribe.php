<?php
// POST /api/ai/transcribe (multipart: audio, language? = hi|en|auto)  — Pro: voice doubts.
// Speech to text with Groq Whisper; the app then sends the text to the AI Tutor as a normal doubt.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/ai.php';

const VOICE_MAX_BYTES = 8 * 1024 * 1024;

$uid = authenticate();
$db  = getDB();
requirePro($db, $uid, 'Voice doubts');

$f = $_FILES['audio'] ?? null;
if (!is_array($f) || ($f['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) sendError('Recording is required');
if ($f['error'] === UPLOAD_ERR_INI_SIZE || $f['size'] > VOICE_MAX_BYTES) sendError('Recording is too long. Keep it under 2 minutes.', 413);
if ($f['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($f['tmp_name'])) sendError('Upload failed. Please try again.');

$ext = strtolower(pathinfo((string) ($f['name'] ?? ''), PATHINFO_EXTENSION));
if (!in_array($ext, ['m4a', 'mp4', 'aac', 'wav', 'mp3', 'ogg', 'webm', 'flac'], true)) $ext = 'm4a';
$lang = (string) ($_POST['language'] ?? 'auto');

$fields = [
    'file'            => new CURLFile($f['tmp_name'], 'audio/' . ($ext === 'm4a' ? 'mp4' : $ext), "voice.$ext"),
    'model'           => $_ENV['GROQ_WHISPER_MODEL'] ?? 'whisper-large-v3-turbo',
    'response_format' => 'json',
    'temperature'     => '0',
    // A hint keeps exam words (formulas, subject names) spelled the way students write them.
    'prompt'          => 'Exam doubt from an Indian student about GATE, JEE, NEET, UPSC or SSC topics.',
];
if (in_array($lang, ['hi', 'en'], true)) $fields['language'] = $lang;

$started = microtime(true);
$ch = curl_init('https://api.groq.com/openai/v1/audio/transcriptions');
curl_setopt_array($ch, [
    CURLOPT_RETURNTRANSFER => true,
    CURLOPT_POST           => true,
    CURLOPT_POSTFIELDS     => $fields,
    CURLOPT_TIMEOUT        => 60,
    CURLOPT_HTTPHEADER     => ['Authorization: Bearer ' . ($_ENV['GROQ_API_KEY'] ?? '')],
]);
$resp = json_decode((string) curl_exec($ch), true);
curl_close($ch);

$text = trim((string) ($resp['text'] ?? ''));
// Whisper is billed per audio second, not tokens, so only the call itself is logged.
aiLogCall('groq', $fields['model'], $text !== '', 0, 0, 0, (int) ((microtime(true) - $started) * 1000),
    $text === '' ? ($resp['error']['message'] ?? 'empty') : null);
if ($text === '') {
    error_log('transcribe failed: ' . ($resp['error']['message'] ?? 'empty'));
    sendError("Couldn't catch that. Please speak clearly and try again.", 422);
}
sendSuccess(['text' => mb_substr($text, 0, 2000)]);
