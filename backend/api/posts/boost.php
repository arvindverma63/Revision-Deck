<?php
// POST /api/posts/boost { post_id }  — Pro: pin your own post to the top of the Threads feed for 24 hours.
// PRO_BOOSTS_PER_30_DAYS boosts per rolling 30 days. GET-style status is returned on success.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$postId = (int) ($input['post_id'] ?? 0);
if ($postId <= 0) sendError('post_id is required');

$db = getDB();
requirePro($db, $uid, 'Boosting posts');

$post = loadVisiblePost($db, $postId);
if ((string) $post['user_id'] !== $uid) sendError('You can only boost your own posts', 403);

$st = $db->prepare('SELECT boosted_until > UTC_TIMESTAMP() FROM posts WHERE id = ?');
$st->execute([$postId]);
if ((int) $st->fetchColumn() === 1) sendError('This post is already boosted');

$st = $db->prepare('SELECT COUNT(*) FROM post_boosts WHERE user_id = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 30 DAY');
$st->execute([$uid]);
$used = (int) $st->fetchColumn();
if ($used >= PRO_BOOSTS_PER_30_DAYS) {
    sendError('You have used all ' . PRO_BOOSTS_PER_30_DAYS . ' boosts for the last 30 days.', 429);
}

$db->prepare('UPDATE posts SET boosted_until = UTC_TIMESTAMP() + INTERVAL 24 HOUR WHERE id = ?')->execute([$postId]);
$db->prepare('INSERT INTO post_boosts (user_id, post_id, created_at) VALUES (?, ?, UTC_TIMESTAMP())')->execute([$uid, $postId]);

sendSuccess([
    'post_id'         => $postId,
    'boosts_left'     => PRO_BOOSTS_PER_30_DAYS - $used - 1,
    'boosts_per_month'=> PRO_BOOSTS_PER_30_DAYS,
], 'Post boosted to the top of Threads for 24 hours');
