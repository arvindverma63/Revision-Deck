<?php
// POST /api/posts/comment {post_id, body}  → adds a comment and notifies the post's author.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$postId = (int) ($input['post_id'] ?? 0);
$body   = trim((string) ($input['body'] ?? ''));

if ($postId <= 0) sendError('post_id is required');
if ($body === '') sendError('Comment cannot be empty');
if (mb_strlen($body, 'UTF-8') > COMMENT_MAX_CHARS) sendError('Comment is too long (max ' . COMMENT_MAX_CHARS . ' characters)');

$db   = getDB();
$post = loadVisiblePost($db, $postId);
assertPostRate($db, 'post_comments', $uid, 30, 10, 'commenting');

$db->prepare('INSERT INTO post_comments (post_id, user_id, body, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP())')
   ->execute([$postId, $uid, $body]);
$id = (int) $db->lastInsertId();
recountPost($db, $postId);

$st = $db->prepare(
    "SELECT c.id, c.post_id, c.user_id, c.body, c.created_at, COALESCE(u.name, '') AS user_name, u.avatar_url AS user_avatar
     FROM post_comments c LEFT JOIN users u ON u.id = c.user_id WHERE c.id = ?"
);
$st->execute([$id]);
$comment = formatCommentRow($st->fetch(), $uid, (string) $post['user_id']);

// Let the author know (not for their own comments).
if ((string) $post['user_id'] !== $uid && fcmConfigured()) {
    $t = $db->prepare('SELECT fcm_token FROM users WHERE id = ?');
    $t->execute([$post['user_id']]);
    $token = trim((string) ($t->fetchColumn() ?: ''));
    if ($token !== '') {
        $snippet = mb_strlen($body, 'UTF-8') > 120 ? mb_substr($body, 0, 117, 'UTF-8') . '…' : $body;
        fcmSendToken($token, ['type' => 'post_comment', 'post_id' => (string) $postId, 'comment_id' => (string) $id],
            ['title' => $comment['user_name'] . ' commented on your post', 'body' => $snippet]);
    }
}

$c = $db->prepare('SELECT comment_count FROM posts WHERE id = ?');
$c->execute([$postId]);
sendSuccess(['comment' => $comment, 'comment_count' => (int) $c->fetchColumn()], 'Comment added');
