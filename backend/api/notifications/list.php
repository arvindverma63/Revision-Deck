<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid = authenticate();
$db  = getDB();

$stmt = $db->prepare(
    "SELECT n.id, n.type, n.title, n.body, n.deck_id, n.is_read,
            DATE_FORMAT(n.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            d.id AS d_id, d.user_id AS d_user_id, d.title AS d_title, d.exam AS d_exam,
            d.subject AS d_subject, d.is_public AS d_is_public, d.card_count AS d_card_count
     FROM notifications n
     LEFT JOIN decks d ON d.id = n.deck_id
     WHERE n.user_id = ?
     ORDER BY n.created_at DESC, n.id DESC
     LIMIT 50"
);
$stmt->execute([$uid]);

$items = array_map(function ($r) {
    $deck = $r['d_id'] !== null ? [
        'id'         => (int) $r['d_id'],
        'user_id'    => $r['d_user_id'],
        'title'      => $r['d_title'],
        'exam'       => $r['d_exam'],
        'subject'    => $r['d_subject'],
        'is_public'  => (int) $r['d_is_public'],
        'card_count' => (int) $r['d_card_count'],
    ] : null;
    return [
        'id'         => (int) $r['id'],
        'type'       => $r['type'],
        'title'      => $r['title'],
        'body'       => $r['body'],
        'is_read'    => (bool) $r['is_read'],
        'created_at' => $r['created_at'],
        'deck'       => $deck,
    ];
}, $stmt->fetchAll());

$unread = $db->prepare('SELECT COUNT(*) FROM notifications WHERE user_id = ? AND is_read = 0');
$unread->execute([$uid]);

sendSuccess(['items' => $items, 'unread' => (int) $unread->fetchColumn()]);
