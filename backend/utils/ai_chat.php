<?php
// Shared AI Tutor chat helpers: system prompt, saved history, saving a turn, topic titles.
require_once __DIR__ . '/ai.php';

/** Tutor system prompt personalised to the aspirant. */
function tutorSystemPrompt(array $profile, string $exam): string {
    $context = aspirantContext($profile, $exam);
    return "You are a friendly, expert tutor for Indian $exam exam aspirants, replying inside a mobile chat app.\n"
        . "Personalise explanations to the student below: connect topics to their exam, go slower on their weak subjects, "
        . "and suggest next steps that fit their stage and daily study time.\n"
        . ($context !== '' ? "$context\n" : '')
        . languageInstruction($profile['language'] ?? 'english') . "\n"
        . "Formatting rules: plain text in short paragraphs, under 250 words unless asked for a plan or quiz. "
        . "Use lines starting with '• ' for lists and '1. ' for steps. Use **bold** only for key terms. "
        . "Never use markdown tables, headings, HTML tags or LaTeX.";
}

/**
 * Last turns of the conversation: saved messages when continuing a chat, otherwise client-sent history.
 * Returns [history, chatsTableAvailable]. Sends 404 if the chat isn't the user's.
 */
function loadTutorHistory(PDO $db, string $uid, int $chatId, mixed $clientHistory): array {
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
    if (!$chatId && is_array($clientHistory)) {
        $history = array_slice($clientHistory, -6);
    }
    return [$history, $hasChats];
}

/** History turns as chat messages (text only). */
function historyMessages(array $history): array {
    $out = [];
    foreach ($history as $turn) {
        $role    = ($turn['role'] ?? '') === 'assistant' ? 'assistant' : 'user';
        $content = mb_substr(trim((string) ($turn['content'] ?? '')), 0, 2000);
        if ($content !== '') $out[] = ['role' => $role, 'content' => $content];
    }
    return $out;
}

/**
 * Saves the question and answer, creating the chat if needed.
 * Returns [chatId (0 if not saved), topic of a new chat or null].
 */
function saveTutorTurn(PDO $db, string $uid, int $chatId, string $exam, string $question, ?string $display, string $answer, string $topicSource): array {
    $topic = null;
    try {
        if (!$chatId) {
            $topic = chatTopic($topicSource, $exam);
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
    return [$chatId, $topic];
}

/** Short topic title for a new chat; falls back to the first words of the text. */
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
