<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

$q       = trim((string) ($_GET['q'] ?? ''));
$filter  = (string) ($_GET['filter'] ?? 'all');
$sort    = (string) ($_GET['sort'] ?? 'new');
$page    = max(1, (int) ($_GET['page'] ?? 1));
$perPage = min(100, max(5, (int) ($_GET['per_page'] ?? 25)));

$where  = [];
$params = [];
if ($q !== '') {
    $where[] = '(u.name LIKE ? OR u.email LIKE ? OR u.phone LIKE ? OR u.city LIKE ? OR u.exam LIKE ? OR u.id = ?)';
    $like = '%' . $q . '%';
    array_push($params, $like, $like, $like, $like, $like, $q);
}
switch ($filter) {
    case 'pro':      $where[] = ADMIN_PRO_SQL; break;
    case 'free':     $where[] = 'NOT ' . ADMIN_PRO_SQL; break;
    case 'new':      $where[] = 'u.created_at >= NOW() - INTERVAL 7 DAY'; break;
    case 'active':   $where[] = 'u.last_active >= NOW() - INTERVAL 7 DAY'; break;
    case 'inactive': $where[] = 'u.last_active < NOW() - INTERVAL 30 DAY'; break;
    case 'blocked':  $where[] = 'u.blocked_at IS NOT NULL'; break;
}
$whereSql = $where ? 'WHERE ' . implode(' AND ', $where) : '';

$orderSql = match ($sort) {
    'active' => 'u.last_active DESC',
    'name'   => 'u.name IS NULL, u.name ASC',
    'decks'  => 'deck_count DESC',
    default  => 'u.created_at DESC',
};

$total = (int) adminScalar($db, "SELECT COUNT(*) FROM users u $whereSql", $params);

$offset = ($page - 1) * $perPage;
$rows = adminRows($db,
    "SELECT u.id, u.name, u.email, u.phone, u.avatar_url, u.exam, u.target_year, u.city, u.level, u.streak,
            u.is_public, u.pro_expires_at, u.last_active, u.created_at, u.blocked_at,
            " . ADMIN_PRO_SQL . " AS pro,
            (SELECT COUNT(*) FROM decks d WHERE d.user_id = u.id) AS deck_count,
            (SELECT COUNT(*) FROM practice_sessions p WHERE p.user_id = u.id) AS practice_count,
            (SELECT COALESCE(SUM(a.chat_used + a.deck_used + a.quiz_used),0) FROM ai_usage_daily a WHERE a.user_id = u.id) AS ai_total
     FROM users u $whereSql ORDER BY $orderSql LIMIT $perPage OFFSET $offset",
    $params);

foreach ($rows as &$r) {
    $r['pro'] = (bool) $r['pro'];
    $r['is_public'] = (bool) $r['is_public'];
    foreach (['deck_count', 'practice_count', 'ai_total', 'streak'] as $k) $r[$k] = (int) $r[$k];
}

sendSuccess(['users' => $rows, 'total' => $total, 'page' => $page, 'per_page' => $perPage]);
