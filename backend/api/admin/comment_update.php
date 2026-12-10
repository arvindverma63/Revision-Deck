<?php
// Admin: moderate a Threads comment (visible | hidden | deleted). Keeps the post's comment count in sync.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';
require_once __DIR__ . '/../../utils/posts.php';

requireAdmin();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$id     = (int) ($input['id'] ?? 0);
$status = (string) ($input['status'] ?? '');
if ($id < 1 || !in_array($status, ['visible', 'hidden', 'deleted'], true)) sendError('id and a valid status are required');

$db = getDB();
$st = $db->prepare('SELECT post_id FROM post_comments WHERE id = ?');
$st->execute([$id]);
$postId = (int) $st->fetchColumn();
if (!$postId) sendError('Comment not found', 404);

$db->prepare('UPDATE post_comments SET status = ? WHERE id = ?')->execute([$status, $id]);
// Restoring clears its reports so it isn't auto-hidden again by the same reports.
if ($status === 'visible') {
    $db->prepare('DELETE FROM post_reports WHERE comment_id = ?')->execute([$id]);
}
recountPost($db, $postId);
sendSuccess(['id' => $id, 'status' => $status], 'Updated');
