<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid = authenticate();

$input = json_decode(file_get_contents('php://input'), true) ?? [];
$text  = trim($input['text'] ?? '');
$topic = trim($input['topic'] ?? '');
$count = (int) ($input['count'] ?? 15);
$level = in_array($input['level'] ?? '', DECK_LEVELS, true) ? $input['level'] : 'medium';

if ($text === '' && $topic === '') {
    sendError('Provide study notes or a topic');
}

$db = getDB();
assertAiQuota($db, $uid, 'deck');
$profile = loadAspirant($db, $uid);
$exam    = trim($input['exam'] ?? '') ?: ($profile['exam'] ?? 'General');

try {
    $cards = generateCards($profile, $exam, $topic, $notes = $text, $count, $level, $input['language'] ?? null);
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

recordAiUsage($db, $uid, 'deck');
sendSuccess($cards, 'Flashcards generated successfully');
