<?php
// Recent app-wide activity for the admin panel.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

sendSuccess([
    'payments' => adminRows($db,
        'SELECT p.order_id, p.payment_id, p.amount_paise, p.currency, p.plan, p.status, p.created_at, p.paid_at,
                p.user_id, u.name, u.email
         FROM payments p LEFT JOIN users u ON u.id = p.user_id ORDER BY p.created_at DESC LIMIT 50'),
    'decks' => adminRows($db,
        'SELECT d.id, d.title, d.subject, d.exam, d.card_count, d.is_public, d.created_at, d.user_id, u.name
         FROM decks d LEFT JOIN users u ON u.id = d.user_id ORDER BY d.created_at DESC LIMIT 50'),
    'groups' => adminRows($db,
        'SELECT g.id, g.name, g.exam, g.created_at, g.creator_id, u.name AS creator,
                (SELECT COUNT(*) FROM group_members m WHERE m.group_id = g.id) AS members,
                (SELECT COUNT(*) FROM group_messages gm WHERE gm.group_id = g.id) AS messages,
                (SELECT MAX(gm.created_at) FROM group_messages gm WHERE gm.group_id = g.id) AS last_message_at
         FROM study_groups g LEFT JOIN users u ON u.id = g.creator_id ORDER BY g.created_at DESC LIMIT 50'),
    'practice' => adminRows($db,
        'SELECT p.created_at, p.known, p.total, p.duration_sec, p.user_id, u.name, d.title
         FROM practice_sessions p LEFT JOIN users u ON u.id = p.user_id LEFT JOIN decks d ON d.id = p.deck_id
         ORDER BY p.created_at DESC LIMIT 50'),
    'ai_chats' => adminRows($db,
        'SELECT c.topic, c.exam, c.updated_at, c.user_id, u.name,
                (SELECT COUNT(*) FROM ai_messages m WHERE m.chat_id = c.id) AS messages
         FROM ai_chats c LEFT JOIN users u ON u.id = c.user_id ORDER BY c.updated_at DESC LIMIT 50'),
    'ai_top_users' => adminRows($db,
        'SELECT a.user_id, u.name, SUM(a.chat_used) chat, SUM(a.deck_used) deck, SUM(a.quiz_used) quiz,
                SUM(a.chat_used + a.deck_used + a.quiz_used) total
         FROM ai_usage_daily a LEFT JOIN users u ON u.id = a.user_id
         WHERE a.usage_date >= UTC_DATE() - INTERVAL 7 DAY
         GROUP BY a.user_id, u.name ORDER BY total DESC LIMIT 15'),
]);
