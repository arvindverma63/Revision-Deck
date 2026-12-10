<?php
// POST /api/posts/report {post_id, comment_id?, reason}
// Hides the item for the reporter right away; after POST_HIDE_REPORTS different reporters it's hidden for everyone
// until an admin reviews it (admin panel → Threads).
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?: [];
$postId    = (int) ($input['post_id'] ?? 0);
$commentId = max(0, (int) ($input['comment_id'] ?? 0));
$reason    = (string) ($input['reason'] ?? 'other');
if (!in_array($reason, ['spam', 'abuse', 'misleading', 'off_topic', 'other'], true)) $reason = 'other';
if ($postId <= 0) sendError('post_id is required');

$db = getDB();
loadVisiblePost($db, $postId);
if ($commentId > 0) {
    $st = $db->prepare('SELECT 1 FROM post_comments WHERE id = ? AND post_id = ?');
    $st->execute([$commentId, $postId]);
    if (!$st->fetchColumn()) sendError('Comment not found', 404);
}
assertPostRate($db, 'post_reports', $uid, 20, 60, 'reporting');

$db->prepare(
    'INSERT IGNORE INTO post_reports (post_id, comment_id, user_id, reason, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$postId, $commentId, $uid, $reason]);

$st = $db->prepare('SELECT COUNT(*) FROM post_reports WHERE post_id = ? AND comment_id = ?');
$st->execute([$postId, $commentId]);
if ((int) $st->fetchColumn() >= POST_HIDE_REPORTS) {
    if ($commentId > 0) {
        $db->prepare("UPDATE post_comments SET status = 'hidden' WHERE id = ? AND status = 'visible'")->execute([$commentId]);
        recountPost($db, $postId);
    } else {
        $db->prepare("UPDATE posts SET status = 'hidden' WHERE id = ? AND status = 'visible'")->execute([$postId]);
    }
}
sendSuccess([], 'Thanks for reporting. We\'ll review it.');
