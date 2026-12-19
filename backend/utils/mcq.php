<?php
/**
 * Shared MCQ generator for group quiz battles, timed mock tests and the daily current-affairs quiz.
 * Large sets are split into batches that run in parallel on Groq (curl_multi), so 100 questions take
 * about as long as 20. Each question carries a short sub-topic so reports can group accuracy by topic.
 */
require_once __DIR__ . '/ai.php';

const MCQ_BATCH = 15;

/**
 * Runs several Groq chat payloads at once. Returns one string|null per payload, same order.
 */
function groqParallel(array $payloads, int $timeout = 90): array {
    $started = microtime(true);
    $mh = curl_multi_init();
    $handles = [];
    $headers = [];
    foreach ($payloads as $i => $payload) {
        $headers[$i] = [];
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
            CURLOPT_HEADERFUNCTION => function ($ch, string $line) use (&$headers, $i) {
                $p = strpos($line, ':');
                if ($p !== false) $headers[$i][strtolower(trim(substr($line, 0, $p)))] = trim(substr($line, $p + 1));
                return strlen($line);
            },
        ]);
        curl_multi_add_handle($mh, $ch);
        $handles[$i] = $ch;
    }
    do {
        $status = curl_multi_exec($mh, $running);
        if ($running) curl_multi_select($mh, 1.0);
    } while ($running && $status === CURLM_OK);

    $out = [];
    foreach ($handles as $i => $ch) {
        $json = json_decode((string) curl_multi_getcontent($ch), true);
        $content = $json['choices'][0]['message']['content'] ?? null;
        $out[$i] = is_string($content) && trim($content) !== '' ? $content : null;
        if ($out[$i] === null) error_log('mcq batch failed: ' . ($json['error']['message'] ?? 'empty'));
        $model = (string) ($payloads[$i]['model'] ?? '');
        $u = $json['usage'] ?? [];
        aiSaveGroqLimits($model, $headers[$i]);
        aiLogCall('groq', $model, $out[$i] !== null, (int) ($u['prompt_tokens'] ?? 0), (int) ($u['completion_tokens'] ?? 0),
            (int) ($u['total_tokens'] ?? 0), (int) ((microtime(true) - $started) * 1000),
            $out[$i] === null ? ($json['error']['message'] ?? 'empty response') : null);
        curl_multi_remove_handle($mh, $ch);
        curl_close($ch);
    }
    curl_multi_close($mh);
    return $out;
}

function mcqSystemPrompt(string $exam, string $profileBlock, string $langLine, string $extra = ''): string {
    return implode("\n", array_filter([
        "You write high-quality multiple-choice questions for Indian students preparing for $exam, in the style of real past papers.",
        $profileBlock,
        $langLine,
        $extra,
        'Return valid JSON ONLY: {"questions":[{"question":"...","options":["...","...","...","..."],"correct_option":0,"explanation":"...","topic":"..."}]}',
        'Rules: exactly 4 options (under 120 chars each), one correct answer, question under 300 chars, correct_option is 0..3, '
        . 'explanation is 1-2 crisp sentences, topic is a 1-4 word sub-topic name (e.g. "Thermodynamics", "Indian Polity"). '
        . 'Vary which option is correct. No duplicate questions. Plain readable text only (no markdown or LaTeX).',
    ]));
}

/** Validates and normalises one decoded AI question; null if unusable. */
function normaliseMcq(mixed $q, string $fallbackTopic): ?array {
    if (!is_array($q)) return null;
    $question = trim((string) ($q['question'] ?? ''));
    $rawOpts  = $q['options'] ?? [];
    if ($question === '' || !is_array($rawOpts)) return null;
    $opts = [];
    foreach ($rawOpts as $o) {
        $t = trim(preg_replace('/^\s*[A-Da-d][\).:]\s+/', '', (string) $o));
        if ($t !== '') $opts[] = mb_substr($t, 0, 200);
    }
    if (count($opts) < 2) return null;
    $opts = array_slice($opts, 0, 6);
    $correct = (int) ($q['correct_option'] ?? 0);
    if ($correct < 0 || $correct >= count($opts)) $correct = 0;
    $topic = trim((string) ($q['topic'] ?? '')) ?: $fallbackTopic;
    return [
        'question'       => mb_substr($question, 0, 500),
        'options'        => $opts,
        'correct_option' => $correct,
        'explanation'    => mb_substr(trim((string) ($q['explanation'] ?? '')), 0, 1000),
        'topic'          => mb_substr($topic, 0, 60),
    ];
}

function decodeMcqs(?string $raw, string $fallbackTopic): array {
    if ($raw === null) return [];
    $decoded = json_decode($raw, true);
    if (!is_array($decoded) && preg_match('/\{[\s\S]*\}/', $raw, $m)) $decoded = json_decode($m[0], true);
    if (!is_array($decoded)) return [];
    $items = $decoded['questions'] ?? $decoded['quizzes'] ?? (array_is_list($decoded) ? $decoded : []);
    $out = [];
    foreach ((array) $items as $q) {
        $n = normaliseMcq($q, $fallbackTopic);
        if ($n) $out[] = $n;
    }
    return $out;
}

/**
 * Generates up to $count MCQs. $topics (optional) spreads batches across sub-topics; $extra adds prompt rules.
 * Returns the questions (possibly fewer than asked if the AI fails); throws only when none came back.
 * @throws RuntimeException
 */
function generateMcqs(array $aspirant, string $exam, string $topic, string $notes, int $count,
                      array $topics = [], string $extra = ''): array {
    $count  = max(1, min(100, $count));
    $system = mcqSystemPrompt($exam, aspirantContext($aspirant, $exam), cardLanguageInstruction($aspirant['language'] ?? 'english'), $extra);
    $fallbackTopic = $topic !== '' ? mb_substr($topic, 0, 60) : 'General';

    $all = [];
    $seen = [];
    for ($round = 0; $round < 3 && count($all) < $count; $round++) {
        $need = $count - count($all);
        $batches = (int) ceil($need / MCQ_BATCH);
        $payloads = [];
        for ($b = 0; $b < $batches; $b++) {
            $n = min(MCQ_BATCH, $need - $b * MCQ_BATCH);
            $parts = ["Write exactly $n MCQs for $exam."];
            if ($topic !== '') $parts[] = "Syllabus area: $topic";
            if ($topics) {
                $slice = array_slice($topics, ($b * 3) % max(1, count($topics)), 3) ?: $topics;
                $parts[] = 'Focus on these sub-topics: ' . implode(', ', $slice);
            }
            if ($batches > 1) $parts[] = 'This is batch ' . ($b + 1) . " of $batches: cover different concepts than other batches would (vary difficulty: easy, medium, hard).";
            if ($notes !== '') $parts[] = "Base the questions on this material:\n" . mb_substr($notes, 0, 6000);
            $payloads[] = [
                'model'            => $_ENV['GROQ_MODEL'] ?? 'openai/gpt-oss-20b',
                'messages'         => [['role' => 'system', 'content' => $system], ['role' => 'user', 'content' => implode("\n\n", $parts)]],
                'temperature'      => 0.7,
                'max_tokens'       => 600 + $n * 260,
                'reasoning_effort' => 'low',
                'response_format'  => ['type' => 'json_object'],
            ];
        }
        foreach (groqParallel($payloads) as $raw) {
            foreach (decodeMcqs($raw, $fallbackTopic) as $q) {
                $key = mb_strtolower(preg_replace('/\W+/u', '', $q['question']));
                if (isset($seen[$key])) continue;
                $seen[$key] = true;
                $all[] = $q;
            }
        }
    }

    // Gemini fallback (single call) when Groq produced nothing.
    if (!$all) {
        try {
            $all = decodeMcqs(geminiText("$system\n\nWrite exactly " . min($count, 20) . " MCQs for $exam."
                . ($topic !== '' ? " Topic: $topic." : '') . ($notes !== '' ? "\n\nMaterial:\n" . mb_substr($notes, 0, 6000) : '')), $fallbackTopic);
        } catch (Throwable $e) {
            // fall through
        }
    }
    if (!$all) throw new RuntimeException('Could not generate questions right now. Please try again in a minute.');
    return array_slice($all, 0, $count);
}
