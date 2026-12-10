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

// Threads (public feed). Times are stored in UTC.
$threads = [
    'posts'           => $n("SELECT COUNT(*) FROM posts WHERE status <> 'deleted'"),
    'posts_today'     => $n("SELECT COUNT(*) FROM posts WHERE created_at >= UTC_DATE()"),
    'posts_7d'        => $n("SELECT COUNT(*) FROM posts WHERE created_at >= UTC_TIMESTAMP() - INTERVAL 7 DAY"),
    'hidden'          => $n("SELECT COUNT(*) FROM posts WHERE status = 'hidden'"),
    'reported_posts'  => $n("SELECT COUNT(DISTINCT r.post_id) FROM post_reports r JOIN posts p ON p.id = r.post_id
                             WHERE r.comment_id = 0 AND p.status <> 'deleted'"),
    'comments'        => $n("SELECT COUNT(*) FROM post_comments WHERE status <> 'deleted'"),
    'comments_today'  => $n("SELECT COUNT(*) FROM post_comments WHERE created_at >= UTC_DATE()"),
    'replies'         => $n("SELECT COUNT(*) FROM post_comments WHERE parent_id IS NOT NULL AND status <> 'deleted'"),
    'photo_comments'  => $n("SELECT COUNT(*) FROM post_comments WHERE image_url IS NOT NULL AND image_url <> '' AND status <> 'deleted'"),
    'comment_likes'   => $n("SELECT COUNT(*) FROM post_comment_likes"),
    'post_likes'      => $n("SELECT COUNT(*) FROM post_likes"),
    'reported_comments' => $n("SELECT COUNT(DISTINCT r.comment_id) FROM post_reports r JOIN post_comments c ON c.id = r.comment_id
                               WHERE r.comment_id > 0 AND c.status <> 'deleted'"),
    'posters_7d'      => $n("SELECT COUNT(DISTINCT user_id) FROM posts WHERE created_at >= UTC_TIMESTAMP() - INTERVAL 7 DAY"),
];
// Trending hashtags (30 days), same rule as the app's /posts/tags.
require_once __DIR__ . '/../../utils/posts.php';
$tagCounts = [];
foreach (adminRows($db, "SELECT body FROM posts WHERE status = 'visible' AND body LIKE '%#%'
                          AND created_at > UTC_TIMESTAMP() - INTERVAL 30 DAY ORDER BY id DESC LIMIT 1000") as $r) {
    foreach (extractHashtags((string) $r['body']) as $tag) $tagCounts[$tag] = ($tagCounts[$tag] ?? 0) + 1;
}
arsort($tagCounts);
$threads['tags'] = [];
foreach (array_slice($tagCounts, 0, 12, true) as $tag => $c) $threads['tags'][] = ['label' => '#' . $tag, 'c' => $c];

// Photo doubts. Vision: the photo itself went to the AI (2 credits), saved with a "[Photo of a question" marker.
// Scan: on-device OCR text sent as a normal question, shown in the chat as "📷 …".
$visionSql = "m.role = 'user' AND m.content LIKE '[Photo of a question%'";
$scanSql   = "m.role = 'user' AND m.display LIKE '📷%' AND m.content NOT LIKE '[Photo of a question%'";
$photo = [
    'vision_today' => $n("SELECT COUNT(*) FROM ai_messages m WHERE $visionSql AND m.created_at >= UTC_DATE()"),
    'vision_total' => $n("SELECT COUNT(*) FROM ai_messages m WHERE $visionSql"),
    'scan_today'   => $n("SELECT COUNT(*) FROM ai_messages m WHERE $scanSql AND m.created_at >= UTC_DATE()"),
    'scan_total'   => $n("SELECT COUNT(*) FROM ai_messages m WHERE $scanSql"),
    'users_30d'    => $n("SELECT COUNT(DISTINCT c.user_id) FROM ai_messages m JOIN ai_chats c ON c.id = m.chat_id
                          WHERE ($visionSql OR $scanSql) AND m.created_at >= UTC_TIMESTAMP() - INTERVAL 30 DAY"),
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
    $days[date('Y-m-d', strtotime("-$i day"))] = ['signups' => 0, 'practice' => 0, 'ai' => 0, 'messages' => 0, 'threads' => 0, 'active' => 0];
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
// Threads activity = posts + comments.
$fill('threads', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM posts WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
$fill('threads', adminRows($db, 'SELECT DATE(created_at) d, COUNT(*) c FROM post_comments WHERE created_at >= CURDATE() - INTERVAL 29 DAY GROUP BY d'));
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
    'threads'     => $threads,
    'photo_doubts'=> $photo,
    'revenue'     => $revenue,
    'series'      => $series,
    'breakdown'   => $breakdown,
    'recent_users'=> $recentUsers,
    'server_time' => gmdate('c'),
]);
