<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];

$topic    = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 200);
$notes    = trim((string) ($input['notes'] ?? ''));
$quantity = (int) ($input['quantity'] ?? 10);
$level    = in_array($input['level'] ?? '', DECK_LEVELS, true) ? $input['level'] : 'medium';

if ($topic === '' && $notes === '') {
    sendError('Enter a topic or paste some study material');
}

$db      = getDB();
assertAiQuota($db, $uid, 'deck');
$profile = loadAspirant($db, $uid);
$exam    = trim((string) ($input['exam'] ?? '')) ?: ($profile['exam'] ?? 'General');

try {
    $cards = generateCards($profile, $exam, $topic, $notes, $quantity, $level, $input['language'] ?? null);
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

$subject = deckSubtitle($level);
$title   = trim((string) ($input['title'] ?? '')) ?: ($topic !== '' ? $topic : 'My notes');
$deckId  = createDeckWithCards($db, $uid, $title, $exam, $subject, $cards, $level);

$quota = recordAiUsage($db, $uid, 'deck');

sendSuccess([
    'deck_id'    => $deckId,
    'title'      => $title,
    'exam'       => $exam,
    'subject'    => $subject,
    'card_count' => count($cards),
    'ai_quota'   => $quota,
], 'Deck created');
