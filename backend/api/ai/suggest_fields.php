<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$query = trim((string) ($input['query'] ?? ''));
if (mb_strlen($query, 'UTF-8') > 120) {
    $query = mb_substr($query, 0, 120);
}

$fallback = ['CAT', 'CLAT', 'CUET', 'UGC NET', 'Bank PO', 'IELTS', 'NIMCET', 'NDA'];

try {
    $userHint = $query !== ''
        ? "The student typed this hint/interest/course: \"$query\". Suggest 6 concise exam names or study fields closely matching or related to that."
        : "Suggest 6 popular competitive exams or study fields (other than JEE, GATE, UPSC, NEET, SSC, CA) such as MBA, Law, Banking, PG entrance, Coding, or Medical PG.";

    $prompt = <<<PROMPT
$userHint
Return strict JSON: {"fields": ["Field 1", "Field 2", ...]}.
Rules:
- Each field name must be short (2 to 28 characters), clean, title/acronym cased, with no explanations or numbering.
- Do not include JEE, GATE, UPSC, NEET, SSC, CA, or "Other".
PROMPT;

    $raw = groqChat([
        ['role' => 'system', 'content' => 'You return JSON only.'],
        ['role' => 'user', 'content' => $prompt],
    ], 300, true, 'low');

    $parsed = json_decode($raw, true);
    $items  = is_array($parsed['fields'] ?? null) ? $parsed['fields'] : [];
    $clean  = [];
    $skip   = ['jee', 'gate', 'upsc', 'neet', 'ssc', 'ca', 'other'];

    foreach ($items as $item) {
        if (!is_string($item)) continue;
        $label = trim(preg_replace('/\s+/', ' ', $item));
        if ($label === '' || in_array(strtolower($label), $skip, true)) continue;
        if (mb_strlen($label, 'UTF-8') > 40) {
            $label = mb_substr($label, 0, 40);
        }
        if (!in_array($label, $clean, true)) {
            $clean[] = $label;
        }
        if (count($clean) >= 6) break;
    }

    sendSuccess(['fields' => !empty($clean) ? $clean : array_slice($fallback, 0, 6), 'source' => 'ai']);
} catch (Throwable $e) {
    sendSuccess(['fields' => array_slice($fallback, 0, 6), 'source' => 'fallback']);
}
