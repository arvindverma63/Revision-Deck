<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

$n = fn(string $sql, array $p = []) => (int) adminScalar($db, $sql, $p);

$users = [
    'total'       => $n('SELECT COUNT(*) FROM users'),
    'new_today'   => $n('SELECT COUNT(*) FROM users WHERE created_at >= CURDATE()'),
    'new_7d'      => $n('SELECT COUNT(*) FROM users WHERE created_at >= NOW() - INTERVAL 7 DAY'),
    'new_30d'     => $n('SELECT COUNT(*) FROM users WHERE created_at >= NOW() - INTERVAL 30 DAY'),
    'active_24h'  => $n('SELECT COUNT(*) FROM users WHERE last_active >= NOW() - INTERVAL 1 DAY'),
    'active_7d'   => $n('SELECT COUNT(*) FROM users WHERE last_active >= NOW() - INTERVAL 7 DAY'),
    'pro'         => $n('SELECT COUNT(*) FROM users u WHERE ' . ADMIN_PRO_SQL),
    'public'      => $n('SELECT COUNT(*) FROM users WHERE is_public = 1'),
    'with_google' => $n("SELECT COUNT(*) FROM users WHERE email IS NOT NULL AND email <> ''"),
    'push_ready'  => $n("SELECT COUNT(*) FROM users WHERE fcm_token IS NOT NULL AND fcm_token <> ''"),
];

$content = [
    'decks'             => $n('SELECT COUNT(*) FROM decks'),
    'public_decks'      => $n('SELECT COUNT(*) FROM decks WHERE is_public = 1'),
    'cards'             => $n('SELECT COUNT(*) FROM cards'),
    'boxes'             => $n('SELECT COUNT(*) FROM deck_boxes'),
    'groups'            => $n('SELECT COUNT(*) FROM study_groups'),
    'group_messages'    => $n('SELECT COUNT(*) FROM group_messages'),
    'direct_messages'   => $n('SELECT COUNT(*) FROM direct_messages'),
    'polls'             => $n('SELECT COUNT(*) FROM group_polls'),
    'active_stories'    => $n('SELECT COUNT(*) FROM user_stories WHERE expires_at > UTC_TIMESTAMP()'),
    'matches_accepted'  => $n("SELECT COUNT(*) FROM matches WHERE status = 'accepted'"),
    'practice_sessions' => $n('SELECT COUNT(*) FROM practice_sessions'),
    'practice_7d'       => $n('SELECT COUNT(*) FROM practice_sessions WHERE created_at >= UTC_TIMESTAMP() - INTERVAL 7 DAY'),
    'cards_practised'   => $n('SELECT COALESCE(SUM(total),0) FROM practice_sessions'),
    'ai_chats'          => $n('SELECT COUNT(*) FROM ai_chats'),
    'schedules_active'  => $n('SELECT COUNT(*) FROM deck_schedules WHERE active = 1'),
    'contact_new'       => $n("SELECT COUNT(*) FROM contact_messages WHERE status = 'new'"),
];

$aiToday = adminRows($db,
    'SELECT COALESCE(SUM(chat_used),0) chat, COALESCE(SUM(deck_used),0) deck, COALESCE(SUM(quiz_used),0) quiz,
            COUNT(DISTINCT user_id) users
     FROM ai_usage_daily WHERE usage_date = UTC_DATE()');
$ai = array_map('intval', $aiToday[0] ?? ['chat' => 0, 'deck' => 0, 'quiz' => 0, 'users' => 0]);

$revenue = [
    'paid_count'   => $n("SELECT COUNT(*) FROM payments WHERE status = 'paid'"),
    'total_paise'  => $n("SELECT COALESCE(SUM(amount_paise),0) FROM payments WHERE status = 'paid'"),
    'paise_30d'    => $n("SELECT COALESCE(SUM(amount_paise),0) FROM payments WHERE status = 'paid' AND paid_at >= UTC_TIMESTAMP() - INTERVAL 30 DAY"),
    'abandoned'    => $n("SELECT COUNT(*) FROM payments WHERE status <> 'paid'"),
];

// 30-day daily series, keyed by date.
$days = [];
for ($i = 29; $i >= 0; $i--) {
    $days[date('Y-m-d', strtotime("-$i day"))] = ['signups' => 0, 'practice' => 0, 'ai' => 0, 'messages' => 0, 'active' => 0];
}
$fill = function (string $key, array $rows) use (&$days) {
    foreach ($rows as $r) {
        if (isset($days[$r['d']])) $days[$r['d']][$key] += (int) $r['c'];
    }
};
$fill('signups', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM users WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
$fill('practice', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM practice_sessions WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
$fill('ai', adminRows($db, 'SELECT usage_date d, SUM(chat_used + deck_used + quiz_used) c FROM ai_usage_daily WHERE usage_date >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
$fill('messages', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM group_messages WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
$fill('messages', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM direct_messages WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
// "Active" = distinct users who practised or used AI that day.
$fill('active', adminRows($db,
    'SELECT d, COUNT(DISTINCT user_id) c FROM (
        SELECT DATE(created_at) d, user_id FROM practice_sessions WHERE created_at >= CURDATE() - INTERVAL 29 DAY
        UNION SELECT usage_date d, user_id FROM ai_usage_daily WHERE usage_date >= CURDATE() - INTERVAL 29 DAY
     ) x GROUP BY d'));
$series = [];
foreach ($days as $d => $v) $series[] = ['date' => $d] + $v;

$breakdown = [
    'exam'  => adminRows($db, "SELECT COALESCE(NULLIF(exam,''),'Not set') label, COUNT(*) c FROM users GROUP BY label ORDER BY c DESC LIMIT 10"),
    'level' => adminRows($db, "SELECT COALESCE(level,'Not set') label, COUNT(*) c FROM users GROUP BY label ORDER BY c DESC"),
    'city'  => adminRows($db, "SELECT COALESCE(NULLIF(TRIM(city),''),'Not set') label, COUNT(*) c FROM users GROUP BY label ORDER BY c DESC LIMIT 10"),
];

$recentUsers = adminRows($db,
    'SELECT u.id, u.name, u.email, u.phone, u.exam, u.avatar_url, u.created_at, ' . ADMIN_PRO_SQL . ' AS pro
     FROM users u ORDER BY u.created_at DESC LIMIT 8');

sendSuccess([
    'users'       => $users,
    'content'     => $content,
    'ai_today'    => $ai,
    'revenue'     => $revenue,
    'series'      => $series,
    'breakdown'   => $breakdown,
    'recent_users'=> $recentUsers,
    'server_time' => gmdate('c'),
]);
