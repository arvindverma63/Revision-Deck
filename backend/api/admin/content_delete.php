<?php
// Admin: remove one piece of chat content for everyone. POST {kind: group_message|direct_message|story, id}
// Attachments are deleted from the server too. Threads posts/comments use post-update / comment-update instead.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';
require_once __DIR__ . '/../../utils/chat_media.php';

requireAdmin();
$input = json_decode(file_get_contents('php://input'), true) ?: [];
$kind  = (string) ($input['kind'] ?? '');
$id    = (int) ($input['id'] ?? 0);
if ($id < 1) sendError('id is required');

$db = getDB();

/** Deletes an attachment's file now instead of waiting for it to expire. */
$dropMedia = function (int $mediaId) use ($db): void {
    if ($mediaId < 1) return;
    $db->prepare('UPDATE chat_media SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 SECOND WHERE id = ?')->execute([$mediaId]);
    cleanupExpiredChatMedia($db, 20);
};

switch ($kind) {
    case 'group_message':
        $mediaId = (int) adminScalar($db, 'SELECT COALESCE(media_id, 0) FROM group_messages WHERE id = ?', [$id]);
        $st = $db->prepare('DELETE FROM group_messages WHERE id = ?');
        $st->execute([$id]);
        if (!$st->rowCount()) sendError('Message not found', 404);
        adminRows($db, "DELETE FROM message_reactions WHERE kind = 'group' AND message_id = ?", [$id]);
        $dropMedia($mediaId);
        break;
    case 'direct_message':
        $mediaId = (int) adminScalar($db, 'SELECT COALESCE(media_id, 0) FROM direct_messages WHERE id = ?', [$id]);
        $st = $db->prepare('DELETE FROM direct_messages WHERE id = ?');
        $st->execute([$id]);
        if (!$st->rowCount()) sendError('Message not found', 404);
        adminRows($db, "DELETE FROM message_reactions WHERE kind = 'dm' AND message_id = ?", [$id]);
        $dropMedia($mediaId);
        break;
    case 'story':
        $st = $db->prepare('DELETE FROM user_stories WHERE id = ?');
        $st->execute([$id]);
        if (!$st->rowCount()) sendError('Story not found', 404);
        adminRows($db, 'DELETE FROM story_views WHERE story_id = ?', [$id]);
        break;
    default:
        sendError('Unknown kind');
}

sendSuccess(['kind' => $kind, 'id' => $id], 'Removed');
