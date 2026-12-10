<?php
// POST /api/posts/like {post_id, liked?}  → sets (or toggles, when liked is omitted) the viewer's like.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$postId = (int) ($input['post_id'] ?? 0);
if ($postId <= 0) sendError('post_id is required');

$db = getDB();
loadVisiblePost($db, $postId);

$st = $db->prepare('SELECT 1 FROM post_likes WHERE post_id = ? AND user_id = ?');
$st->execute([$postId, $uid]);
$has  = (bool) $st->fetchColumn();
$want = array_key_exists('liked', $input) ? (bool) $input['liked'] : !$has;

if ($want && !$has) {
    $db->prepare('INSERT IGNORE INTO post_likes (post_id, user_id, created_at) VALUES (?, ?, UTC_TIMESTAMP())')
       ->execute([$postId, $uid]);
} elseif (!$want && $has) {
    $db->prepare('DELETE FROM post_likes WHERE post_id = ? AND user_id = ?')->execute([$postId, $uid]);
}
recountPost($db, $postId);

$c = $db->prepare('SELECT like_count FROM posts WHERE id = ?');
$c->execute([$postId]);
sendSuccess(['post_id' => $postId, 'liked' => $want, 'like_count' => (int) $c->fetchColumn()]);
