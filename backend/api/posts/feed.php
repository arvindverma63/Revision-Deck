<?php
// GET /api/posts/feed?exam=&category=&tag=&mine=1&user_id=&before_id=
// Newest first, 20 per page. Posts the viewer reported are left out.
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
if ($beforeId > 0)    { $where[] = 'p.id < ?';       $params[] = $beforeId; }

$st = $db->prepare(postSelectSql() . ' WHERE ' . implode(' AND ', $where) . ' ORDER BY p.id DESC LIMIT ' . ($limit + 1));
$st->execute($params);
$rows = $st->fetchAll();

$hasMore = count($rows) > $limit;
$rows    = array_slice($rows, 0, $limit);
$posts   = array_map(fn($r) => formatPostRow($r, $uid), $rows);

sendSuccess([
    'posts'     => $posts,
    'has_more'  => $hasMore,
    'before_id' => $hasMore && $posts ? end($posts)['id'] : null,
]);
