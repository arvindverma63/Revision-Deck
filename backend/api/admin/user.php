<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

$id = trim((string) ($_GET['id'] ?? ''));
if ($id === '') sendError('id is required');

$user = adminRows($db,
    'SELECT u.id, u.name, u.email, u.phone, u.avatar_url, u.exam, u.target_year, u.city, u.area, u.level,
            u.study_time, u.study_style, u.streak, u.is_public, u.is_pro, u.pro_expires_at, u.last_active, u.created_at, u.blocked_at, u.blocked_reason,
            (u.fcm_token IS NOT NULL AND u.fcm_token <> \'\') AS push_ready, ' . ADMIN_PRO_SQL . ' AS pro
     FROM users u WHERE u.id = ?', [$id])[0] ?? null;
if (!$user) sendError('User not found', 404);
$user['pro'] = (bool) $user['pro'];
$user['push_ready'] = (bool) $user['push_ready'];

$n = fn(string $sql) => (int) adminScalar($db, $sql, [$id]);
$counts = [
    'decks'             => $n('SELECT COUNT(*) FROM decks WHERE user_id = ?'),
    'cards'             => $n('SELECT COUNT(*) FROM cards c JOIN decks d ON d.id = c.deck_id WHERE d.user_id = ?'),
    'boxes'             => $n('SELECT COUNT(*) FROM deck_boxes WHERE user_id = ?'),
    'practice_sessions' => $n('SELECT COUNT(*) FROM practice_sessions WHERE user_id = ?'),
    'cards_practised'   => $n('SELECT COALESCE(SUM(total),0) FROM practice_sessions WHERE user_id = ?'),
    'ai_chats'          => $n('SELECT COUNT(*) FROM ai_chats WHERE user_id = ?'),
    'groups'            => $n('SELECT COUNT(*) FROM group_members WHERE user_id = ?'),
    'group_messages'    => $n('SELECT COUNT(*) FROM group_messages WHERE user_id = ?'),
    'dms_sent'          => $n('SELECT COUNT(*) FROM direct_messages WHERE sender_id = ?'),
    'posts'             => $n('SELECT COUNT(*) FROM posts WHERE user_id = ?'),
    'comments'          => $n('SELECT COUNT(*) FROM post_comments WHERE user_id = ?'),
    'stories'           => $n('SELECT COUNT(*) FROM user_stories WHERE user_id = ?'),
    'reports_against'   => $n('SELECT COUNT(*) FROM post_reports r JOIN posts p ON p.id = r.post_id WHERE p.user_id = ?'),
    'schedules'         => $n('SELECT COUNT(*) FROM deck_schedules WHERE user_id = ? AND active = 1'),
    'partners'          => (int) adminScalar($db,
        "SELECT COUNT(*) FROM matches WHERE status = 'accepted' AND (user_id = ? OR matched_user_id = ?)", [$id, $id]),
];

sendSuccess([
    'user'      => $user,
    'aspirant'  => adminRows($db, 'SELECT branch, attempt, daily_hours, prep_stage, strong_subjects, weak_subjects, goal, language
                                   FROM aspirant_profiles WHERE user_id = ?', [$id])[0] ?? null,
    'counts'    => $counts,
    'decks'     => adminRows($db, 'SELECT id, title, subject, exam, card_count, is_public, created_at
                                   FROM decks WHERE user_id = ? ORDER BY created_at DESC LIMIT 10', [$id]),
    'practice'  => adminRows($db, 'SELECT p.created_at, p.known, p.total, p.duration_sec, d.title
                                   FROM practice_sessions p LEFT JOIN decks d ON d.id = p.deck_id
                                   WHERE p.user_id = ? ORDER BY p.created_at DESC LIMIT 10', [$id]),
    'ai_usage'  => adminRows($db, 'SELECT usage_date, chat_used, deck_used, quiz_used
                                   FROM ai_usage_daily WHERE user_id = ? ORDER BY usage_date DESC LIMIT 14', [$id]),
    'ai_topics' => adminRows($db, 'SELECT topic, exam, updated_at FROM ai_chats WHERE user_id = ? ORDER BY updated_at DESC LIMIT 10', [$id]),
    'groups'    => adminRows($db, 'SELECT g.id, g.name, g.exam, m.joined_at FROM group_members m
                                   JOIN study_groups g ON g.id = m.group_id WHERE m.user_id = ? ORDER BY m.joined_at DESC', [$id]),
    'payments'  => adminRows($db, 'SELECT order_id, payment_id, amount_paise, currency, plan, status, created_at, paid_at
                                   FROM payments WHERE user_id = ? ORDER BY created_at DESC LIMIT 20', [$id]),
]);
