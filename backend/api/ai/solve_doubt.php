<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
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
$context = aspirantContext($profile, $exam);

// Conversation context: saved chat messages when continuing a chat, otherwise client-sent history.
$history = [];
$hasChats = true;
try {
    if ($chatId) {
        $own = $db->prepare('SELECT id FROM ai_chats WHERE id = ? AND user_id = ?');
        $own->execute([$chatId, $uid]);
        if (!$own->fetch()) {
            sendError('Chat not found', 404);
        }
        $h = $db->prepare('SELECT role, content FROM (SELECT id, role, content FROM ai_messages WHERE chat_id = ? ORDER BY id DESC LIMIT 6) t ORDER BY id');
        $h->execute([$chatId]);
        $history = $h->fetchAll();
    }
} catch (PDOException $e) {
    $hasChats = false; // ai_chats not migrated yet
}
if (!$chatId && is_array($input['history'] ?? null)) {
    $history = array_slice($input['history'], -6);
}

$system = "You are a friendly, expert tutor for Indian $exam exam aspirants, replying inside a mobile chat app.\n"
    . "Personalise explanations to the student below: connect topics to their exam, go slower on their weak subjects, "
    . "and suggest next steps that fit their stage and daily study time.\n"
    . ($context !== '' ? "$context\n" : '')
    . languageInstruction($profile['language'] ?? 'english') . "\n"
    . "Formatting rules: plain text in short paragraphs, under 250 words unless asked for a plan or quiz. "
    . "Use lines starting with '• ' for lists and '1. ' for steps. Use **bold** only for key terms. "
    . "Never use markdown tables, headings, HTML tags or LaTeX.";

$messages = [['role' => 'system', 'content' => $system]];
foreach ($history as $turn) {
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

$topic = null;
if ($hasChats) {
    try {
        if (!$chatId) {
            $topic = chatTopic($display ?? $question, $exam);
            $db->prepare('INSERT INTO ai_chats (user_id, topic, exam, created_at, updated_at) VALUES (?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())')
               ->execute([$uid, $topic, $exam]);
            $chatId = (int) $db->lastInsertId();
        } else {
            $db->prepare('UPDATE ai_chats SET updated_at = UTC_TIMESTAMP() WHERE id = ?')->execute([$chatId]);
        }
        $ins = $db->prepare('INSERT INTO ai_messages (chat_id, role, content, display, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())');
        $ins->execute([$chatId, 'user', $question, $display]);
        $ins->execute([$chatId, 'assistant', $answer, null]);
    } catch (PDOException $e) {
        $chatId = 0;
    }
}

$quota = recordAiUsage($db, $uid, 'chat');
sendSuccess(['answer' => $answer, 'chat_id' => $chatId ?: null, 'topic' => $topic, 'ai_quota' => $quota], 'Doubt solved');

/** Short topic title for a new chat; falls back to the first words of the question. */
function chatTopic(string $text, string $exam): string {
    $fallback = mb_substr(preg_replace('/\s+/', ' ', $text), 0, 48);
    try {
        $title = groqChat([
            ['role' => 'system', 'content' => 'You name study chats. Reply with only a 2-5 word topic title in Title Case, no quotes or punctuation at the end.'],
            ['role' => 'user', 'content' => "Exam: $exam\nFirst message: " . mb_substr($text, 0, 500)],
        ], 60);
        $title = trim(preg_replace('/[\r\n"*#]+/', ' ', $title));
        $title = rtrim($title, " .:");
        return $title !== '' && mb_strlen($title) <= 60 ? $title : $fallback;
    } catch (RuntimeException $e) {
        return $fallback;
    }
}
