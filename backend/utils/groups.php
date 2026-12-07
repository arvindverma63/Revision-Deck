<?php
require_once __DIR__ . '/response.php';

/**
 * Verifies the group exists and the user is a member; aborts with 404/403 otherwise.
 */
function assertGroupMember(PDO $db, int $groupId, string $uid): void {
    $stmt = $db->prepare('SELECT id FROM study_groups WHERE id = ?');
    $stmt->execute([$groupId]);
    if (!$stmt->fetch()) {
        sendError('Group not found', 404);
    }

    $stmt = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
    $stmt->execute([$groupId, $uid]);
    if (!$stmt->fetch()) {
        sendError('Not a member of this group', 403);
    }
}

function formatGroupMessageRow(array $row): array {
    $img = trim((string) ($row['image_url'] ?? ''));
    return [
        'id'         => (int) $row['id'],
        'group_id'   => (int) $row['group_id'],
        'user_id'    => $row['user_id'],
        'user_name'  => $row['user_name'] ?: 'Student',
        'message'    => $row['message'],
        'image_url'  => $img !== '' ? $img : null,
        'created_at' => $row['created_at'],
    ];
}
