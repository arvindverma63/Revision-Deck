<?php

function loadAspirant(PDO $db, string $uid): array {
    $stmt = $db->prepare('SELECT name, exam, target_year, city, level, study_time, study_style FROM users WHERE id = ?');
    $stmt->execute([$uid]);
    $user = $stmt->fetch() ?: [];

    $profile = [];
    try {
        $stmt = $db->prepare('SELECT * FROM aspirant_profiles WHERE user_id = ?');
        $stmt->execute([$uid]);
        $profile = $stmt->fetch() ?: [];
    } catch (PDOException $e) {
        // Table not migrated yet: personalise from the users row only.
    }

    $decode = fn($v) => is_string($v) && $v !== '' ? (json_decode($v, true) ?: []) : [];
    return array_merge($user, $profile, [
        'strong_subjects' => $decode($profile['strong_subjects'] ?? ''),
        'weak_subjects'   => $decode($profile['weak_subjects'] ?? ''),
    ]);
}

function aspirantContext(array $p, string $exam = ''): string {
    $exam = $exam !== '' ? $exam : ($p['exam'] ?? '');
    $lines = [];
    $prep = trim($exam . (!empty($p['branch']) ? " ({$p['branch']})" : '') . (!empty($p['target_year']) ? " {$p['target_year']}" : ''));
    if ($prep !== '') $lines[] = "Preparing for: $prep";
    if (!empty($p['attempt']))     $lines[] = 'Attempt number: ' . (int) $p['attempt'];
    if (!empty($p['prep_stage']))  $lines[] = 'Preparation stage: ' . str_replace('_', ' ', $p['prep_stage']);
    if (!empty($p['level']))       $lines[] = "Level: {$p['level']}";
    if (!empty($p['daily_hours'])) $lines[] = "Studies about {$p['daily_hours']} hours per day";
    if (!empty($p['study_time']))  $lines[] = "Prefers studying in the {$p['study_time']}";
    if (!empty($p['weak_subjects']))   $lines[] = 'Weak subjects: ' . implode(', ', $p['weak_subjects']);
    if (!empty($p['strong_subjects'])) $lines[] = 'Strong subjects: ' . implode(', ', $p['strong_subjects']);
    if (!empty($p['goal']))        $lines[] = "Goal: {$p['goal']}";
    return $lines ? "Student profile:\n- " . implode("\n- ", $lines) : '';
}

function languageInstruction(?string $lang): string {
    return match ($lang) {
        'hinglish' => 'Reply in Hinglish (Hindi written in Roman script, mixed naturally with English technical terms).',
        'hindi'    => 'Reply in simple Hindi (Devanagari), keeping standard English technical terms where natural.',
        default    => 'Reply in clear English.',
    };
}

const AI_LANGUAGES = ['english', 'hinglish', 'hindi'];

function cardLanguageInstruction(?string $lang): string {
    return match ($lang) {
        'hinglish' => 'Language: write every question and answer in Hinglish (Hindi in Roman script, naturally mixed '
                    . 'with English technical terms), e.g. "Paging ka main purpose kya hai?".',
        'hindi'    => 'Language: write every question and answer in simple Hindi (Devanagari script). Keep formulas, '
                    . 'units and standard technical terms in English where that is how students learn them.',
        default    => 'Language: write in clear, simple English.',
    };
}

/** @throws RuntimeException with a user-presentable message */
function groqChat(array $messages, int $maxTokens = 1200, bool $json = false, string $effort = 'low'): string {
    $payload = [
        'model'            => $_ENV['GROQ_MODEL'] ?? 'openai/gpt-oss-20b',
        'messages'         => $messages,
        'temperature'      => 0.6,
        'max_tokens'       => $maxTokens,
        'reasoning_effort' => $effort,
    ];
    if ($json) $payload['response_format'] = ['type' => 'json_object'];
    return groqRequest($payload);
}

/**
 * Groq vision model: $messages are text turns; the last user turn gets $prompt plus the image.
 * @throws RuntimeException
 */
function groqVision(array $messages, string $prompt, string $mime, string $base64, int $maxTokens = 1500): string {
    $messages[] = ['role' => 'user', 'content' => [
        ['type' => 'text', 'text' => $prompt],
        ['type' => 'image_url', 'image_url' => ['url' => "data:$mime;base64,$base64"]],
    ]];
    // Groq retires vision models often, so try a short list (GROQ_VISION_MODEL first when set).
    $models = array_values(array_unique(array_filter([
        $_ENV['GROQ_VISION_MODEL'] ?? null,
        'qwen/qwen3.8-27b',
        'qwen/qwen3.6-27b',
        'meta-llama/llama-4-maverick-17b-128e-instruct',
    ])));
    $errors = [];
    foreach ($models as $model) {
        $payload = [
            'model'       => $model,
            'messages'    => $messages,
            'temperature' => 0.4,
            'max_tokens'  => $maxTokens,
        ];
        // Qwen models think out loud by default; keep that out of the answer.
        if (str_starts_with($model, 'qwen/')) $payload['reasoning_format'] = 'hidden';
        try {
            return stripThinking(groqRequest($payload, 90));
        } catch (RuntimeException $e) {
            $errors[] = "$model: " . $e->getMessage();
            // Only move on when the model itself is unavailable; other errors won't change.
            if (!preg_match('/does not exist|not have access|decommissioned|not supported|reasoning_format/i', $e->getMessage())) break;
        }
    }
    throw new RuntimeException(implode(' | ', $errors));
}

/** Removes a leading <think>…</think> block some models emit. */
function stripThinking(string $text): string {
    $clean = trim(preg_replace('/^\s*<think>.*?<\/think>/s', '', $text));
    return $clean !== '' ? $clean : $text;
}

/**
 * Gemini with an image: same arguments as groqVision (system + text turns, then prompt + image).
 * @throws RuntimeException
 */
function geminiVision(array $messages, string $prompt, string $mime, string $base64): string {
    $key = $_ENV['GEMINI_API_KEY'] ?? '';
    if ($key === '') throw new RuntimeException('Gemini is not configured');
    $model = $_ENV['GEMINI_MODEL'] ?? 'gemini-2.5-flash';

    $system = '';
    $contents = [];
    foreach ($messages as $m) {
        if ($m['role'] === 'system') { $system .= $m['content'] . "\n"; continue; }
        $contents[] = ['role' => $m['role'] === 'assistant' ? 'model' : 'user', 'parts' => [['text' => $m['content']]]];
    }
    $contents[] = ['role' => 'user', 'parts' => [
        ['text' => $prompt],
        ['inline_data' => ['mime_type' => $mime, 'data' => $base64]],
    ]];
    $body = ['contents' => $contents];
    if ($system !== '') $body['system_instruction'] = ['parts' => [['text' => trim($system)]]];

    $ch = curl_init("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent");
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => json_encode($body),
        CURLOPT_TIMEOUT        => 90,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/json', "x-goog-api-key: $key"],
    ]);
    $response = curl_exec($ch);
    $curlErr  = curl_error($ch);
    curl_close($ch);

    $result = json_decode($response ?: '', true);
    $text = '';
    foreach ($result['candidates'][0]['content']['parts'] ?? [] as $part) {
        $text .= $part['text'] ?? '';
    }
    if (trim($text) === '') {
        throw new RuntimeException('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'));
    }
    return $text;
}

/**
 * Larger reasoning model for work where quality matters more than speed (exam-level answers, syllabi, notes).
 * Falls back to the default model if the large one is unavailable or slow.
 * @throws RuntimeException
 */
function groqDeep(array $messages, int $maxTokens = 3000, bool $json = false, string $effort = 'medium'): string {
    $payload = [
        'model'            => $_ENV['GROQ_DEEP_MODEL'] ?? 'openai/gpt-oss-120b',
        'messages'         => $messages,
        'temperature'      => 0.5,
        'max_tokens'       => $maxTokens,
        'reasoning_effort' => $effort,
    ];
    if ($json) $payload['response_format'] = ['type' => 'json_object'];
    try {
        return groqRequest($payload, 90);
    } catch (RuntimeException $e) {
        return groqChat($messages, $maxTokens, $json, 'medium');
    }
}

/** @throws RuntimeException with a user-presentable message */
function groqRequest(array $payload, int $timeout = 60): string {
    $ch = curl_init('https://api.groq.com/openai/v1/chat/completions');
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => json_encode($payload),
        CURLOPT_TIMEOUT        => $timeout,
        CURLOPT_HTTPHEADER     => [
            'Content-Type: application/json',
            'Authorization: Bearer ' . ($_ENV['GROQ_API_KEY'] ?? ''),
        ],
    ]);
    $response = curl_exec($ch);
    $curlErr  = curl_error($ch);
    curl_close($ch);

    $result  = json_decode($response ?: '', true);
    $content = $result['choices'][0]['message']['content'] ?? null;
    if (!is_string($content) || trim($content) === '') {
        throw new RuntimeException('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'));
    }
    return $content;
}

/** @throws RuntimeException */
function geminiText(string $prompt): string {
    $key = $_ENV['GEMINI_API_KEY'] ?? '';
    if ($key === '') throw new RuntimeException('Gemini is not configured');
    $model = $_ENV['GEMINI_MODEL'] ?? 'gemini-2.5-flash';

    $ch = curl_init("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$key");
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => json_encode(['contents' => [['parts' => [['text' => $prompt]]]]]),
        CURLOPT_TIMEOUT        => 60,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/json'],
    ]);
    $response = curl_exec($ch);
    $curlErr  = curl_error($ch);
    curl_close($ch);

    $result = json_decode($response ?: '', true);
    $text   = $result['candidates'][0]['content']['parts'][0]['text'] ?? '';
    if ($text === '') {
        throw new RuntimeException('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'));
    }
    return $text;
}

/**
 * Gemini chat (system + text turns) with thinking: much better than the Groq models at exam-level reasoning,
 * so it answers "important / difficult questions" requests. @throws RuntimeException
 */
function geminiChat(array $messages, int $maxTokens = 8000, int $timeout = 75): string {
    $key = $_ENV['GEMINI_API_KEY'] ?? '';
    if ($key === '') throw new RuntimeException('Gemini is not configured');
    $model = $_ENV['GEMINI_DEEP_MODEL'] ?? ($_ENV['GEMINI_MODEL'] ?? 'gemini-2.5-flash');
    $system = '';
    $contents = [];
    foreach ($messages as $m) {
        if ($m['role'] === 'system') { $system .= $m['content'] . "\n"; continue; }
        $contents[] = ['role' => $m['role'] === 'assistant' ? 'model' : 'user', 'parts' => [['text' => (string) $m['content']]]];
    }
    $body = ['contents' => $contents, 'generationConfig' => ['temperature' => 0.4, 'maxOutputTokens' => $maxTokens]];
    if ($system !== '') $body['system_instruction'] = ['parts' => [['text' => trim($system)]]];
    $ch = curl_init("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent");
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => json_encode($body),
        CURLOPT_TIMEOUT        => $timeout,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/json', "x-goog-api-key: $key"],
    ]);
    $response = curl_exec($ch);
    $curlErr  = curl_error($ch);
    curl_close($ch);
    $result = json_decode($response ?: '', true);
    $text = '';
    foreach ($result['candidates'][0]['content']['parts'] ?? [] as $part) {
        if (empty($part['thought'])) $text .= $part['text'] ?? '';
    }
    if (trim($text) === '') throw new RuntimeException('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'));
    return $text;
}

/** Best available model for exam-level answers: Gemini, then the large Groq model. @throws RuntimeException */
function deepAnswer(array $messages, int $maxTokens = 8000): string {
    try {
        return geminiChat($messages, $maxTokens);
    } catch (RuntimeException $e) {
        return groqDeep($messages, $maxTokens, false, 'high');
    }
}
/**
 * Gemini with Google Search grounding: for facts that must be current and official (exam syllabi and patterns).
 * Returns the model text (grounding can't be combined with JSON mode, so ask for JSON in the prompt and parse it).
 * @throws RuntimeException
 */
function geminiGrounded(string $system, string $prompt, int $timeout = 90): string {
    $key = $_ENV['GEMINI_API_KEY'] ?? '';
    if ($key === '') throw new RuntimeException('Gemini is not configured');
    $model = $_ENV['GEMINI_MODEL'] ?? 'gemini-2.5-flash';
    $body = [
        'system_instruction' => ['parts' => [['text' => $system]]],
        'contents'           => [['role' => 'user', 'parts' => [['text' => $prompt]]]],
        'tools'              => [['google_search' => new stdClass()]],
        'generationConfig'   => ['temperature' => 0.2],
    ];
    $ch = curl_init("https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent");
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => json_encode($body),
        CURLOPT_TIMEOUT        => $timeout,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/json', "x-goog-api-key: $key"],
    ]);
    $response = curl_exec($ch);
    $curlErr  = curl_error($ch);
    curl_close($ch);
    $result = json_decode($response ?: '', true);
    $text = '';
    foreach ($result['candidates'][0]['content']['parts'] ?? [] as $part) $text .= $part['text'] ?? '';
    if (trim($text) === '') throw new RuntimeException('AI service error: ' . ($result['error']['message'] ?? $curlErr ?: 'empty response'));
    return $text;
}

/** Extracts a list of {question, answer} cards from raw model output. */
function parseFlashcards(string $raw): array {
    $data = json_decode($raw, true);
    if (is_array($data) && isset($data['cards']) && is_array($data['cards'])) {
        $data = $data['cards'];
    }
    if (!is_array($data) || !array_is_list($data)) {
        if (preg_match('/\[[\s\S]*\]/', $raw, $m)) $data = json_decode($m[0], true);
    }
    if (!is_array($data)) return [];

    $cards = [];
    foreach ($data as $c) {
        $q = trim((string) ($c['question'] ?? ''));
        $a = trim((string) ($c['answer'] ?? ''));
        if ($q !== '' && $a !== '') $cards[] = ['question' => $q, 'answer' => $a];
    }
    return $cards;
}
