<?php
// GET /api/posts/feed?exam=&category=&tag=&q=&has_image=1&sort=new|top&mine=1&user_id=&before_id=&offset=
// 20 per page: newest first (before_id paging) or top of the last 30 days (offset paging).
// Posts the viewer reported are left out.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid      = authenticate();
$db       = getDB();
$exam     = trim((string) ($_GET['exam'] ?? ''));
$category = trim((string) ($_GET['category'] ?? ''));
$beforeId = max(0, (int) ($_GET['before_id'] ?? 0));
$authorId = trim((string) ($_GET['user_id'] ?? ''));
if (!empty($_GET['mine'])) $authorId = $uid;
$limit = 20;

$where  = ["p.status = 'visible'",
           "NOT EXISTS (SELECT 1 FROM users bu WHERE bu.id = p.user_id AND bu.blocked_at IS NOT NULL)",
           "NOT EXISTS (SELECT 1 FROM post_reports r WHERE r.post_id = p.id AND r.comment_id = 0 AND r.user_id = ?)"];
$params = [$uid, $uid];
if ($exam !== '')     { $where[] = 'p.exam = ?';     $params[] = mb_substr($exam, 0, 60); }
if ($category !== '' && in_array($category, POST_CATEGORIES, true)) { $where[] = 'p.category = ?'; $params[] = $category; }
if ($authorId !== '') { $where[] = 'p.user_id = ?';  $params[] = $authorId; }
$tag = normalizeTag((string) ($_GET['tag'] ?? ''));
if ($tag !== '') {
    // Whole hashtag only: #gate matches "#gate " and "#gate," but not "#gate2027". Case-insensitive via the column collation.
    $where[]  = 'p.body LIKE ? AND p.body REGEXP ?';
    $params[] = '%#' . $tag . '%';
    $params[] = '#' . $tag . '([^[:alnum:]_]|$)';
}
// Free-text search over the post and the author's name (each word must match somewhere).
$q = trim(preg_replace('/\s+/u', ' ', (string) ($_GET['q'] ?? '')));
if ($q !== '') {
    foreach (array_slice(explode(' ', mb_substr($q, 0, 80)), 0, 5) as $word) {
        $like = '%' . addcslashes($word, '%_\\') . '%';
        $where[]  = '(p.body LIKE ? OR u.name LIKE ?)';
        $params[] = $like;
        $params[] = $like;
    }
}
if (!empty($_GET['has_image'])) $where[] = "p.image_url IS NOT NULL AND p.image_url <> ''";

// sort=top: most liked/discussed in the last 30 days, paged by offset. Default: newest, paged by before_id.
$top    = ($_GET['sort'] ?? '') === 'top';
$offset = max(0, min(500, (int) ($_GET['offset'] ?? 0)));
if ($top) {
    $where[] = 'p.created_at > UTC_TIMESTAMP() - INTERVAL 30 DAY';
    $order   = ' ORDER BY (p.like_count + 2 * p.comment_count) DESC, p.id DESC LIMIT ' . ($limit + 1) . " OFFSET $offset";
} else {
    if ($beforeId > 0) { $where[] = 'p.id < ?'; $params[] = $beforeId; }
    $order = ' ORDER BY p.id DESC LIMIT ' . ($limit + 1);
}

$st = $db->prepare(postSelectSql() . ' WHERE ' . implode(' AND ', $where) . $order);
$st->execute($params);
$rows = $st->fetchAll();

$hasMore = count($rows) > $limit;
$rows    = array_slice($rows, 0, $limit);

// Pro boosts: on the first page of the default feed, live boosted posts that match the filters are pinned on top.
if (!$top && $beforeId === 0 && $authorId === '') {
    try {
        $bs = $db->prepare(postSelectSql() . ' WHERE ' . implode(' AND ', $where)
            . ' AND p.boosted_until > UTC_TIMESTAMP() ORDER BY p.boosted_until DESC LIMIT 3');
        $bs->execute($params);
        $boosted = $bs->fetchAll();
        if ($boosted) {
            $ids  = array_map(fn($r) => (int) $r['id'], $boosted);
            $rows = array_merge($boosted, array_values(array_filter($rows, fn($r) => !in_array((int) $r['id'], $ids, true))));
        }
    } catch (PDOException $e) {
        // boosted_until not migrated yet.
    }
}
$posts   = array_map(fn($r) => formatPostRow($r, $uid), $rows);

sendSuccess([
    'posts'       => $posts,
    'has_more'    => $hasMore,
    'before_id'   => !$top && $hasMore && $posts ? end($posts)['id'] : null,
    'next_offset' => $top && $hasMore ? $offset + $limit : null,
]);
