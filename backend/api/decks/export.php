<?php
// GET /api/decks/export?deck_id=  — Pro: deck + all cards for the app to render a printable PDF.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid    = authenticate();
$deckId = (int) ($_GET['deck_id'] ?? 0);
if ($deckId <= 0) sendError('deck_id is required');

$db = getDB();
requirePro($db, $uid, 'Exporting decks to PDF');

$st = $db->prepare('SELECT id, user_id, title, exam, subject, is_public, card_count FROM decks WHERE id = ?');
$st->execute([$deckId]);
$deck = $st->fetch();
if (!$deck || ($deck['user_id'] !== $uid && empty($deck['is_public']))) sendError('Deck not found', 404);

$st = $db->prepare('SELECT question, answer, difficulty FROM cards WHERE deck_id = ? ORDER BY created_at ASC, id ASC');
$st->execute([$deckId]);
$cards = $st->fetchAll();

sendSuccess([
    'deck'  => [
        'id'      => (int) $deck['id'],
        'title'   => $deck['title'],
        'exam'    => $deck['exam'] ?? '',
        'subject' => $deck['subject'] ?? '',
    ],
    'cards' => array_map(fn($c) => [
        'question'   => $c['question'],
        'answer'     => $c['answer'],
        'difficulty' => $c['difficulty'] ?? 'medium',
    ], $cards),
]);
