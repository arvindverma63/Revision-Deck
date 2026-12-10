<?php
// POST /api/posts/delete {post_id}  or  {comment_id}
// A post can be deleted by its author; a comment by its author or the post's author.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?: [];
$postId    = (int) ($input['post_id'] ?? 0);
$commentId = (int) ($input['comment_id'] ?? 0);
$db        = getDB();

if ($commentId > 0) {
    $st = $db->prepare(
        "SELECT c.id, c.post_id, c.user_id, p.user_id AS post_owner
         FROM post_comments c JOIN posts p ON p.id = c.post_id WHERE c.id = ? AND c.status = 'visible'"
    );
    $st->execute([$commentId]);
    $c = $st->fetch();
    if (!$c) sendError('Comment not found', 404);
    if ($c['user_id'] !== $uid && $c['post_owner'] !== $uid) sendError('You can only delete your own comments', 403);
    $db->prepare("UPDATE post_comments SET status = 'deleted' WHERE id = ?")->execute([$commentId]);
    recountPost($db, (int) $c['post_id']);
    sendSuccess(['comment_id' => $commentId], 'Comment deleted');
}

if ($postId <= 0) sendError('post_id or comment_id is required');
$st = $db->prepare('SELECT user_id, status FROM posts WHERE id = ?');
$st->execute([$postId]);
$p = $st->fetch();
if (!$p || $p['status'] === 'deleted') sendError('Post not found', 404);
if ($p['user_id'] !== $uid) sendError('You can only delete your own posts', 403);
$db->prepare("UPDATE posts SET status = 'deleted' WHERE id = ?")->execute([$postId]);
sendSuccess(['post_id' => $postId], 'Post deleted');
