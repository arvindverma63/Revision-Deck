<?php
// Shared AI Tutor chat helpers: system prompt, saved history, saving a turn, topic titles.
require_once __DIR__ . '/ai.php';

/**
 * True when the student wants exam-level depth rather than a quick explanation:
 * important / expected / difficult / tricky questions, PYQ-style practice, detailed or advanced explanations.
 */
function wantsDeepAnswer(string $q): bool {
    return (bool) preg_match('/\b(important|imp|vvi|expected|most asked|frequently asked|repeated|difficult|tough|hard|hardest|'
        . 'advanced?|tricky|challenging|high[ -]?level|exam[ -]?level|topper|pyqs?|previous[ -]?years?|mains|in[ -]?detail|detailed|'
        . 'deep(ly)?|elaborate|thorough|complete notes|full notes|derive|derivation|proof|numericals?|questions? (on|for|from)|'
        . 'practice questions?|mcqs?|quiz me|test me|level up|not basic|more depth)\b/i', $q)
        || preg_match('/(मुश्किल|कठिन|महत्वपूर्ण|महत्त्वपूर्ण|विस्तार|प्रश्न|सवाल|mushkil|mahatvapurn|vistar|sawal|savaal|important wale|tough wale)/u', $q);
}

/** Tutor system prompt personalised to the aspirant. $deep switches to exam-level, detailed answers. */
function tutorSystemPrompt(array $profile, string $exam, bool $deep = false): string {
    $context = aspirantContext($profile, $exam);
    $base = "You are an expert tutor and paper-setter for the Indian $exam exam, replying inside a mobile chat app. "
        . "You know this exam's syllabus, pattern, difficulty and the kind of questions it actually asks.\n"
        . "Pitch every answer at the real level of $exam. Do not give generic, school-level or textbook-introduction answers "
        . "unless the student asks for basics. Be specific: exact facts, numbers, formulae, articles, dates and examples.\n"
        . "Personalise to the student below: connect topics to their exam, go slower on their weak subjects, "
        . "and suggest next steps that fit their stage and daily study time.\n"
        . ($context !== '' ? "$context\n" : '')
        . languageInstruction($profile['language'] ?? 'english') . "\n";

    $mode = $deep
        ? "The student wants EXAM-LEVEL DEPTH. Never answer with a short or basic overview.\n"
          . "• If they ask for important, expected, difficult or practice questions: give 8-12 questions at the true difficulty "
          . "of $exam (moderate to hard, the kind that separates selected candidates), using the formats this exam uses "
          . "(MCQs with 4 options, statement-based, assertion-reason, match the following, numericals, as appropriate). "
          . "Number them. For each give the question, then 'Answer:' with the correct option or value, then 'Why:' with a 1-3 line "
          . "explanation including the trap or common mistake. Cover different sub-topics, not variations of one fact. "
          . "Before writing each question, solve it yourself step by step and make sure exactly one option is correct and the "
          . "stated answer is right; drop any question you cannot verify. Do not claim a question appeared in a specific year's paper.\n"
          . "• If they ask to explain a topic in depth: cover the core concept, the exact exam-relevant facts or formulae, "
          . "how it is usually tested, common traps, a quick memory trick, and finish with 3 exam-style questions with answers.\n"
          . "• If they ask to solve a hard problem: show every step and the shortcut an expert would use.\n"
          . "Length: as long as needed, up to about 900 words.\n"
        : "Keep normal replies focused: usually under 300 words, longer only for plans, quizzes or when asked for detail. "
          . "When it helps, end with one exam-style question to check understanding.\n";

    return $base . $mode
        . "Formatting rules: plain text in short paragraphs. Use lines starting with '• ' for lists and '1. ' for numbered items. "
        . "Use **bold** for key terms and question numbers. Never use markdown tables, headings, HTML tags or LaTeX; "
        . "write formulae in plain text like v = u + at or x^2.";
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
