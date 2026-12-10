<?php
// Admin: moderate a Threads post (visible | hidden | deleted).
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$id     = (int) ($input['id'] ?? 0);
$status = (string) ($input['status'] ?? '');
if ($id < 1 || !in_array($status, ['visible', 'hidden', 'deleted'], true)) sendError('id and a valid status are required');

$db = getDB();
$db->prepare('UPDATE posts SET status = ? WHERE id = ?')->execute([$status, $id]);
// Restoring a post clears its reports so it isn't auto-hidden again by the same reports.
if ($status === 'visible') {
    $db->prepare('DELETE FROM post_reports WHERE post_id = ? AND comment_id = 0')->execute([$id]);
}
sendSuccess(['id' => $id, 'status' => $status], 'Updated');
