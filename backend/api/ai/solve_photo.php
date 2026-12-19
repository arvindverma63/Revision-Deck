<?php
// POST /api/ai/solve-photo (multipart: image, exam?, chat_id?, history? (JSON), note?)
// Sends the photo of a question (handwritten, diagrams, maths) to a vision model and answers in the tutor chat.
// The photo is not stored; the saved chat keeps the model's transcription so follow-ups still work.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_chat.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

// Photo doubts have their own daily allowance ('photo': Free 2, Pro 15) separate from text chats.
const PHOTO_DOUBT_MAX_BYTES = 3 * 1024 * 1024; // Groq caps base64 images at 4 MB

$uid = authenticate();

$file = $_FILES['image'] ?? null;
if (!is_array($file) || ($file['error'] ?? UPLOAD_ERR_NO_FILE) === UPLOAD_ERR_NO_FILE) {
    sendError('Photo is required');
}
if ($file['error'] === UPLOAD_ERR_INI_SIZE || $file['error'] === UPLOAD_ERR_FORM_SIZE || $file['size'] > PHOTO_DOUBT_MAX_BYTES) {
    sendError('Photo is too large. Please use one under 3 MB.', 413);
}
if ($file['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($file['tmp_name'])) {
    sendError('Photo upload failed. Please try again.');
}
$info = @getimagesize($file['tmp_name']);
$mime = $info['mime'] ?? '';
if (!in_array($mime, ['image/jpeg', 'image/png', 'image/webp'], true)) {
    sendError('Please send a JPG, PNG or WebP photo.');
}

$note    = mb_substr(trim((string) ($_POST['note'] ?? '')), 0, 300);
$chatId  = (int) ($_POST['chat_id'] ?? 0);
$clientHistory = json_decode((string) ($_POST['history'] ?? ''), true);

$db      = getDB();
assertAiQuota($db, $uid, 'photo');
$profile = loadAspirant($db, $uid);
$exam    = trim((string) ($_POST['exam'] ?? '')) ?: ($profile['exam'] ?? 'General');

[$history, $hasChats] = loadTutorHistory($db, $uid, $chatId, $clientHistory);
$messages = [['role' => 'system', 'content' => tutorSystemPrompt($profile, $exam, $deep = wantsDeepAnswer($note ?? ''))], ...historyMessages($history)];

$prompt = "The student sent a photo of a question for $exam. It may be printed or handwritten, and may include maths, "
    . "a diagram or a table.\n"
    . "1. Start with a line beginning 'Question: ' and write the question exactly as shown, including any options "
    . "(write maths in plain text such as x^2, sqrt(3), a/b). If the photo has several questions, use the one the student "
    . "points to in their note, otherwise the first complete one.\n"
    . "2. Describe any diagram briefly if it matters for the answer.\n"
    . "3. Solve it step by step, state the correct option if options are given, and end with the final answer on its own line.\n"
    . "If the photo is unreadable or has no question, say so in one short line and ask for a clearer photo."
    . ($note !== '' ? "\n\nStudent's note: $note" : '');

$b64 = base64_encode(file_get_contents($file['tmp_name']));

// Groq (free tier, already configured) first; Gemini as a fallback when its key is set.
$answer = null;
$errors = [];
foreach (['groq', 'gemini'] as $provider) {
    try {
        $answer = $provider === 'groq'
            ? groqVision($messages, $prompt, $mime, $b64)
            : geminiVision($messages, $prompt, $mime, $b64);
        break;
    } catch (RuntimeException $e) {
        $errors[] = "$provider: " . $e->getMessage();
    }
}
if ($answer === null) {
    error_log('solve-photo failed: ' . implode(' | ', $errors));
    // The test account sees provider errors to make deploy checks debuggable.
    $detail = $uid === TEST_UID ? ' [' . implode(' | ', $errors) . ']' : '';
    sendError("Couldn't read this photo right now. Please try again in a minute.$detail", 422);
}

$display  = mb_substr('📷 ' . ($note !== '' ? $note : 'Photo question'), 0, 300);
$question = '[Photo of a question; the transcription is at the start of the reply]' . ($note !== '' ? "\n$note" : '');

// Name the chat from the transcribed question rather than the generic photo label.
$topicSource = $note;
if (preg_match('/Question:\s*(.+)/u', $answer, $m)) $topicSource = $m[1];
if ($topicSource === '') $topicSource = 'Photo question';

$topic = null;
if ($hasChats) {
    [$chatId, $topic] = saveTutorTurn($db, $uid, $chatId, $exam, $question, $display, $answer, $topicSource);
}

$quota = recordAiUsage($db, $uid, 'photo');
sendSuccess(['answer' => $answer, 'chat_id' => $chatId ?: null, 'topic' => $topic, 'ai_quota' => $quota], 'Doubt solved');
