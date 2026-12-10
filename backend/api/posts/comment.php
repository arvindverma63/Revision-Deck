<?php
// POST /api/posts/comment {post_id, body, parent_id?, image_url?}
// Adds a comment (or a reply to one) and notifies the post's author and the person replied to.
// Replies are one level deep: replying to a reply attaches to the same top-level comment.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true) ?: [];
$postId   = (int) ($input['post_id'] ?? 0);
$parentId = (int) ($input['parent_id'] ?? 0);
$body     = trim((string) ($input['body'] ?? ''));
$imageUrl = trim((string) ($input['image_url'] ?? ''));

if ($postId <= 0) sendError('post_id is required');
if ($body === '' && $imageUrl === '') sendError('Comment cannot be empty');
if (mb_strlen($body, 'UTF-8') > COMMENT_MAX_CHARS) sendError('Comment is too long (max ' . COMMENT_MAX_CHARS . ' characters)');
if ($imageUrl !== '' && !isValidImageUrl($imageUrl)) sendError('Invalid image_url');

$db   = getDB();
$post = loadVisiblePost($db, $postId);
assertPostRate($db, 'post_comments', $uid, 30, 10, 'commenting');

// Resolve the reply target: must be a visible comment on this post. Its top-level comment becomes the parent.
$replyToUser = null;
if ($parentId > 0) {
    $p = $db->prepare("SELECT id, parent_id, user_id FROM post_comments WHERE id = ? AND post_id = ? AND status = 'visible'");
    $p->execute([$parentId, $postId]);
    $target = $p->fetch();
    if (!$target) sendError('The comment you replied to was deleted', 404);
    $replyToUser = (string) $target['user_id'];
    $parentId = !empty($target['parent_id']) ? (int) $target['parent_id'] : (int) $target['id'];
}

$db->prepare(
    'INSERT INTO post_comments (post_id, parent_id, user_id, body, image_url, created_at) VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$postId, $parentId > 0 ? $parentId : null, $uid, $body, $imageUrl !== '' ? $imageUrl : null]);
$id = (int) $db->lastInsertId();
recountPost($db, $postId);

$st = $db->prepare(commentSelectSql() . ' WHERE c.id = ?');
$st->execute([$uid, $id]);
$comment = formatCommentRow($st->fetch(), $uid, (string) $post['user_id']);

// Notify: the person replied to, and the post's author (once each, never yourself).
if (fcmConfigured()) {
    $snippet = $body !== '' ? $body : '📷 Photo';
    if (mb_strlen($snippet, 'UTF-8') > 120) $snippet = mb_substr($snippet, 0, 117, 'UTF-8') . '…';
    $targets = [];
    if ($replyToUser !== null && $replyToUser !== $uid) $targets[$replyToUser] = $comment['user_name'] . ' replied to your comment';
    $owner = (string) $post['user_id'];
    if ($owner !== $uid && !isset($targets[$owner])) $targets[$owner] = $comment['user_name'] . ' commented on your post';
    $t = $db->prepare('SELECT fcm_token FROM users WHERE id = ?');
    foreach ($targets as $to => $title) {
        $t->execute([$to]);
        $token = trim((string) ($t->fetchColumn() ?: ''));
        if ($token === '') continue;
        fcmSendToken($token, ['type' => 'post_comment', 'post_id' => (string) $postId, 'comment_id' => (string) $id],
            ['title' => $title, 'body' => $snippet]);
    }
}

$c = $db->prepare('SELECT comment_count FROM posts WHERE id = ?');
$c->execute([$postId]);
sendSuccess(['comment' => $comment, 'comment_count' => (int) $c->fetchColumn()], 'Comment added');
