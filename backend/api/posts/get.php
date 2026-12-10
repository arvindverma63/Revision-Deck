<?php
// GET /api/posts/get?id=  → one post with its comments (oldest first, up to 200).
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid    = authenticate();
$db     = getDB();
$postId = (int) ($_GET['id'] ?? 0);
if ($postId <= 0) sendError('id is required');

$st = $db->prepare(postSelectSql() . " WHERE p.id = ? AND p.status = 'visible'");
$st->execute([$uid, $postId]);
$row = $st->fetch();
if (!$row) sendError('This post is no longer available', 404);
$post = formatPostRow($row, $uid);

$cs = $db->prepare(
    "SELECT c.id, c.post_id, c.user_id, c.body, c.created_at, COALESCE(u.name, '') AS user_name, u.avatar_url AS user_avatar
     FROM post_comments c LEFT JOIN users u ON u.id = c.user_id
     WHERE c.post_id = ? AND c.status = 'visible'
       AND NOT EXISTS (SELECT 1 FROM post_reports r WHERE r.post_id = c.post_id AND r.comment_id = c.id AND r.user_id = ?)
     ORDER BY c.id ASC LIMIT 200"
);
$cs->execute([$postId, $uid]);
$comments = array_map(fn($c) => formatCommentRow($c, $uid, $post['user_id']), $cs->fetchAll());

sendSuccess(['post' => $post, 'comments' => $comments]);
