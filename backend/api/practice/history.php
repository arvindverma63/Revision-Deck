<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$deckId = (int) ($_GET['deck_id'] ?? 0);
$db     = getDB();

$where  = 'ps.user_id = ?' . ($deckId ? ' AND ps.deck_id = ?' : '');
$params = $deckId ? [$uid, $deckId] : [$uid];

$stmt = $db->prepare(
    "SELECT ps.id, ps.deck_id, ps.known, ps.total, ps.duration_sec, ps.review_round,
            DATE_FORMAT(ps.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            d.title AS deck_title, d.exam AS deck_exam, d.subject AS deck_subject,
            d.user_id AS deck_user_id, d.is_public AS deck_is_public, d.card_count AS deck_card_count
     FROM practice_sessions ps
     LEFT JOIN decks d ON d.id = ps.deck_id
     WHERE $where
     ORDER BY ps.created_at DESC, ps.id DESC
     LIMIT 200"
);
$stmt->execute($params);

$sessions = array_map(fn($r) => [
    'id'           => (int) $r['id'],
    'known'        => (int) $r['known'],
    'total'        => (int) $r['total'],
    'duration_sec' => (int) $r['duration_sec'],
    'review_round' => (bool) $r['review_round'],
    'created_at'   => $r['created_at'],
    'deck'         => $r['deck_title'] !== null ? [
        'id'         => (int) $r['deck_id'],
        'user_id'    => $r['deck_user_id'],
        'title'      => $r['deck_title'],
        'exam'       => $r['deck_exam'],
        'subject'    => $r['deck_subject'],
        'is_public'  => (int) $r['deck_is_public'],
        'card_count' => (int) $r['deck_card_count'],
    ] : null,
], $stmt->fetchAll());

$sum = $db->prepare(
    "SELECT COUNT(*) AS sessions, COALESCE(SUM(total), 0) AS cards, COALESCE(SUM(known), 0) AS known,
            COALESCE(SUM(duration_sec), 0) AS seconds
     FROM practice_sessions ps WHERE $where"
);
$sum->execute($params);
$s = $sum->fetch();

sendSuccess([
    'sessions' => $sessions,
    'summary'  => [
        'sessions' => (int) $s['sessions'],
        'cards'    => (int) $s['cards'],
        'known'    => (int) $s['known'],
        'seconds'  => (int) $s['seconds'],
    ],
]);
