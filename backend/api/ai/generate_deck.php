<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';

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
$profile = loadAspirant($db, $uid);
$exam    = trim((string) ($input['exam'] ?? '')) ?: ($profile['exam'] ?? 'General');

try {
    $cards = generateCards($profile, $exam, $topic, $notes, $quantity, $level);
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

$subject = $topic !== '' ? $topic : 'AI generated';
$title   = trim((string) ($input['title'] ?? '')) ?: deckTitle($topic !== '' ? $topic : 'Study notes', $level);
$deckId  = createDeckWithCards($db, $uid, $title, $exam, $subject, $cards, $level);

sendSuccess([
    'deck_id'    => $deckId,
    'title'      => $title,
    'exam'       => $exam,
    'subject'    => $subject,
    'card_count' => count($cards),
], 'Deck created');
