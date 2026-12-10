<?php
// POST /api/posts/comment-like {comment_id, liked?}  → {comment_id, liked, like_count}
// "liked" sets the state explicitly (safe to retry); without it the like is toggled.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?: [];
$commentId = (int) ($input['comment_id'] ?? 0);
if ($commentId <= 0) sendError('comment_id is required');

$db = getDB();
$st = $db->prepare(
    "SELECT c.id FROM post_comments c JOIN posts p ON p.id = c.post_id
     WHERE c.id = ? AND c.status = 'visible' AND p.status = 'visible'"
);
$st->execute([$commentId]);
if (!$st->fetch()) sendError('This comment is no longer available', 404);

$has = $db->prepare('SELECT 1 FROM post_comment_likes WHERE comment_id = ? AND user_id = ?');
$has->execute([$commentId, $uid]);
$current = (bool) $has->fetchColumn();
$want = array_key_exists('liked', $input) ? (bool) $input['liked'] : !$current;

if ($want && !$current) {
    $db->prepare('INSERT IGNORE INTO post_comment_likes (comment_id, user_id, created_at) VALUES (?, ?, UTC_TIMESTAMP())')
       ->execute([$commentId, $uid]);
} elseif (!$want && $current) {
    $db->prepare('DELETE FROM post_comment_likes WHERE comment_id = ? AND user_id = ?')->execute([$commentId, $uid]);
}

$db->prepare('UPDATE post_comments SET like_count = (SELECT COUNT(*) FROM post_comment_likes l WHERE l.comment_id = post_comments.id) WHERE id = ?')
   ->execute([$commentId]);
$c = $db->prepare('SELECT like_count FROM post_comments WHERE id = ?');
$c->execute([$commentId]);

sendSuccess(['comment_id' => $commentId, 'liked' => $want, 'like_count' => (int) $c->fetchColumn()]);
