<?php
// Generic paginated, searchable lists for the admin panel.
// GET /api/admin/list?type=<type>&q=&page=&per_page=&<filter>=&user_id=
// Every column, filter and sort below is whitelisted; user input only reaches SQL as bound params.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

const ADMIN_LISTS = [
    'payments' => [
        'select'  => 'p.id, p.order_id, p.payment_id, p.amount_paise, p.currency, p.plan, p.status, p.created_at, p.paid_at,
                      p.user_id, u.name, u.email, u.avatar_url',
        'from'    => 'payments p LEFT JOIN users u ON u.id = p.user_id',
        'search'  => ['p.order_id', 'p.payment_id', 'u.name', 'u.email'],
        'filters' => ['status' => ['col' => 'p.status', 'values' => ['created', 'paid', 'failed']]],
        'user'    => 'p.user_id',
        'order'   => 'p.created_at DESC',
    ],
    'decks' => [
        'select'  => 'd.id, d.title, d.subject, d.exam, d.card_count, d.is_public, d.created_at, d.user_id, u.name, u.avatar_url,
                      (SELECT COUNT(*) FROM practice_sessions ps WHERE ps.deck_id = d.id) AS sessions',
        'from'    => 'decks d LEFT JOIN users u ON u.id = d.user_id',
        'search'  => ['d.title', 'd.subject', 'd.exam', 'u.name'],
        'filters' => ['is_public' => ['col' => 'd.is_public', 'values' => ['0', '1']]],
        'user'    => 'd.user_id',
        'order'   => 'd.created_at DESC',
    ],
    'groups' => [
        'select'  => 'g.id, g.name AS group_name, g.exam, g.avatar_url AS group_avatar, g.streak, g.created_at, g.creator_id AS user_id,
                      u.name, u.avatar_url,
                      (SELECT COUNT(*) FROM group_members m WHERE m.group_id = g.id) AS members,
                      (SELECT COUNT(*) FROM group_messages gm WHERE gm.group_id = g.id) AS messages,
                      (SELECT MAX(gm.created_at) FROM group_messages gm WHERE gm.group_id = g.id) AS last_message_at',
        'from'    => 'study_groups g LEFT JOIN users u ON u.id = g.creator_id',
        'search'  => ['g.name', 'g.exam', 'u.name'],
        'filters' => [],
        'user'    => 'g.creator_id',
        'order'   => 'g.created_at DESC',
    ],
    'practice' => [
        'select'  => 'p.id, p.known, p.total, p.duration_sec, p.review_round, p.created_at, p.user_id, u.name, u.avatar_url,
                      p.deck_id, d.title',
        'from'    => 'practice_sessions p LEFT JOIN users u ON u.id = p.user_id LEFT JOIN decks d ON d.id = p.deck_id',
        'search'  => ['u.name', 'd.title'],
        'filters' => ['review_round' => ['col' => 'p.review_round', 'values' => ['0', '1']]],
        'user'    => 'p.user_id',
        'order'   => 'p.created_at DESC',
    ],
    'ai_chats' => [
        'select'  => 'c.id, c.topic, c.exam, c.created_at, c.updated_at, c.user_id, u.name, u.avatar_url,
                      (SELECT COUNT(*) FROM ai_messages m WHERE m.chat_id = c.id) AS messages,
                      (SELECT COUNT(*) FROM ai_messages m WHERE m.chat_id = c.id AND m.role = \'user\'
                         AND m.content LIKE \'[Photo of a question%\') AS photos,
                      (SELECT COUNT(*) FROM ai_messages m WHERE m.chat_id = c.id AND m.role = \'user\'
                         AND m.display LIKE \'📷%\' AND m.content NOT LIKE \'[Photo of a question%\') AS scans',
        'from'    => 'ai_chats c LEFT JOIN users u ON u.id = c.user_id',
        'search'  => ['c.topic', 'c.exam', 'u.name'],
        'filters' => [],
        'user'    => 'c.user_id',
        'order'   => 'c.updated_at DESC',
    ],
    'ai_users' => [
        'select'  => 'a.user_id, u.name, u.email, u.avatar_url, SUM(a.chat_used) AS chat, SUM(a.deck_used) AS deck,
                      SUM(a.quiz_used) AS quiz, SUM(a.chat_used + a.deck_used + a.quiz_used) AS total,
                      COUNT(DISTINCT a.usage_date) AS days, MAX(a.usage_date) AS last_used',
        'from'    => 'ai_usage_daily a LEFT JOIN users u ON u.id = a.user_id',
        'search'  => ['u.name', 'u.email'],
        'filters' => [],
        'user'    => 'a.user_id',
        'days'    => 'a.usage_date',
        'group'   => 'a.user_id, u.name, u.email, u.avatar_url',
        'order'   => 'total DESC',
    ],
    'contact' => [
        'select'  => 'c.id, c.name, c.email, c.phone, c.topic, c.message, c.page, c.user_agent, c.status, c.admin_note, c.created_at, c.updated_at,
                      (SELECT u.id FROM users u WHERE u.email = c.email LIMIT 1) AS user_id',
        'from'    => 'contact_messages c',
        'search'  => ['c.name', 'c.email', 'c.phone', 'c.message'],
        'filters' => ['status' => ['col' => 'c.status', 'values' => ['new', 'read', 'resolved']],
                      'topic'  => ['col' => 'c.topic', 'values' => ['account', 'payment', 'report', 'feedback', 'general']]],
        'user'    => 'c.email',
        'order'   => 'c.created_at DESC',
    ],
    'posts' => [
        'select'  => 'p.id, p.category, p.exam, p.body, p.image_url, p.like_count, p.comment_count, p.status, p.created_at,
                      p.user_id, u.name, u.avatar_url,
                      (SELECT COUNT(*) FROM post_reports r WHERE r.post_id = p.id) AS reports',
        'from'    => 'posts p LEFT JOIN users u ON u.id = p.user_id',
        'search'  => ['p.body', 'p.exam', 'u.name'],
        'filters' => ['status'   => ['col' => 'p.status', 'values' => ['visible', 'hidden', 'deleted']],
                      'category' => ['col' => 'p.category', 'values' => ['general', 'exam', 'result', 'doubt', 'resource', 'motivation']]],
        'user'    => 'p.user_id',
        'order'   => 'p.created_at DESC',
    ],
    'post_comments' => [
        'select'  => "c.id, c.post_id, c.parent_id, c.body, c.image_url, c.like_count, c.status, c.created_at,
                      c.user_id, u.name, u.avatar_url, LEFT(p.body, 140) AS post_body, p.status AS post_status,
                      (SELECT COUNT(*) FROM post_reports r WHERE r.comment_id = c.id) AS reports",
        'from'    => 'post_comments c LEFT JOIN users u ON u.id = c.user_id LEFT JOIN posts p ON p.id = c.post_id',
        'search'  => ['c.body', 'u.name', 'p.body'],
        'filters' => ['status' => ['col' => 'c.status', 'values' => ['visible', 'hidden', 'deleted']],
                      'post_id' => ['col' => 'c.post_id', 'values' => null]],
        'user'    => 'c.user_id',
        'order'   => 'c.created_at DESC',
    ],
    // Chat monitoring. Attachments: media_path is turned into media_url below while the file is still on the server.
    'group_messages' => [
        'select'  => "gm.id, gm.group_id, g.name AS group_name, gm.message, gm.msg_type, gm.image_url, gm.created_at,
                      gm.user_id, u.name, u.avatar_url, u.blocked_at,
                      cm.kind AS media_kind, cm.file_name AS media_name, cm.size_bytes AS media_size,
                      cm.path AS media_path, cm.expires_at AS media_expires_at",
        'from'    => 'group_messages gm LEFT JOIN users u ON u.id = gm.user_id
                      LEFT JOIN study_groups g ON g.id = gm.group_id LEFT JOIN chat_media cm ON cm.id = gm.media_id',
        'search'  => ['gm.message', 'u.name', 'g.name', 'cm.file_name'],
        'filters' => ['group_id' => ['col' => 'gm.group_id', 'values' => null],
                      'msg_type' => ['col' => 'gm.msg_type', 'values' => ['text', 'poll', 'quiz', 'video', 'file']]],
        'user'    => 'gm.user_id',
        'order'   => 'gm.id DESC',
    ],
    'direct_messages' => [
        'select'  => "d.id, d.message, d.image_url, d.created_at, d.sender_id AS user_id, u.name, u.avatar_url, u.blocked_at,
                      d.receiver_id, r.name AS receiver_name, r.avatar_url AS receiver_avatar,
                      cm.kind AS media_kind, cm.file_name AS media_name, cm.size_bytes AS media_size,
                      cm.path AS media_path, cm.expires_at AS media_expires_at",
        'from'    => 'direct_messages d LEFT JOIN users u ON u.id = d.sender_id
                      LEFT JOIN users r ON r.id = d.receiver_id LEFT JOIN chat_media cm ON cm.id = d.media_id',
        'search'  => ['d.message', 'u.name', 'r.name', 'cm.file_name'],
        'filters' => [],
        'user'    => 'd.sender_id',
        'order'   => 'd.id DESC',
    ],
    'stories' => [
        'select'  => 's.id, s.image_url, s.caption, s.created_at, s.expires_at, s.user_id, u.name, u.avatar_url,
                      (SELECT COUNT(*) FROM story_views v WHERE v.story_id = s.id) AS views',
        'from'    => 'user_stories s LEFT JOIN users u ON u.id = s.user_id',
        'search'  => ['s.caption', 'u.name'],
        'filters' => [],
        'user'    => 's.user_id',
        'order'   => 's.id DESC',
    ],
    'schedules' => [
        'select'  => 's.id, s.topic, s.exam, s.quantity, s.level, s.frequency, s.local_time, s.weekday, s.active,
                      s.next_run_at, s.last_run_at, s.created_at, s.user_id, u.name, u.avatar_url',
        'from'    => 'deck_schedules s LEFT JOIN users u ON u.id = s.user_id',
        'search'  => ['s.topic', 's.exam', 'u.name'],
        'filters' => ['active' => ['col' => 's.active', 'values' => ['0', '1']]],
        'user'    => 's.user_id',
        'order'   => 's.created_at DESC',
    ],
];

$type = (string) ($_GET['type'] ?? '');
$cfg  = ADMIN_LISTS[$type] ?? null;
if (!$cfg) sendError('Unknown list type');

$page    = max(1, (int) ($_GET['page'] ?? 1));
$perPage = min(100, max(1, (int) ($_GET['per_page'] ?? 25)));
$where   = [];
$params  = [];

$q = trim((string) ($_GET['q'] ?? ''));
if ($q !== '') {
    $where[] = '(' . implode(' OR ', array_map(fn($c) => "$c LIKE ?", $cfg['search'])) . ')';
    foreach ($cfg['search'] as $_) $params[] = '%' . $q . '%';
}
foreach ($cfg['filters'] as $key => $f) {
    $v = (string) ($_GET[$key] ?? '');
    // values = null means any positive id (bound as a parameter).
    if ($f['values'] === null) {
        if ((int) $v > 0) { $where[] = $f['col'] . ' = ?'; $params[] = (int) $v; }
        continue;
    }
    if ($v !== '' && in_array($v, $f['values'], true)) {
        $where[]  = $f['col'] . ' = ?';
        $params[] = $v;
    }
}
$uid = trim((string) ($_GET['user_id'] ?? ''));
if ($uid !== '') {
    $where[]  = $cfg['user'] . ' = ?';
    $params[] = $uid;
}
if (isset($cfg['days'])) {
    $days = (int) ($_GET['days'] ?? 7);
    $days = in_array($days, [1, 7, 30, 90, 365], true) ? $days : 7;
    $where[]  = $cfg['days'] . ' >= UTC_DATE() - INTERVAL ' . ($days - 1) . ' DAY';
}

$whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';
$groupSql = isset($cfg['group']) ? 'GROUP BY ' . $cfg['group'] : '';

try {
    $st = $db->prepare("SELECT COUNT(*) FROM (SELECT 1 FROM {$cfg['from']} $whereSql $groupSql) x");
    $st->execute($params);
    $total = (int) $st->fetchColumn();

    $offset = ($page - 1) * $perPage;
    $st = $db->prepare("SELECT {$cfg['select']} FROM {$cfg['from']} $whereSql $groupSql
                        ORDER BY {$cfg['order']} LIMIT $perPage OFFSET $offset");
    $st->execute($params);
    $rows = $st->fetchAll();
} catch (Throwable $e) {
    sendError('List failed: ' . $e->getMessage(), 422);
}

// Chat attachments: a download link only while the file is still on the server (2 days).
$appUrl = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
foreach ($rows as &$r) {
    if (!array_key_exists('media_path', $r)) break;
    $alive = !empty($r['media_path']) && strtotime($r['media_expires_at'] . ' UTC') > time();
    $r['media_url'] = $alive ? $appUrl . '/backend/uploads/media/' . $r['media_path'] : null;
    unset($r['media_path']);
}
unset($r);

sendSuccess(['rows' => $rows, 'total' => $total, 'page' => $page, 'per_page' => $perPage]);
