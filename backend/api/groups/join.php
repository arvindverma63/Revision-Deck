<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$groupId = (int) ($input['group_id'] ?? 0);

if (!$groupId) {
    sendError('group_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM study_groups WHERE id = ?');
$stmt->execute([$groupId]);
if (!$stmt->fetch()) {
    sendError('Group not found', 404);
}

$stmt = $db->prepare('SELECT COUNT(*) FROM group_members WHERE group_id = ?');
$stmt->execute([$groupId]);
if ((int) $stmt->fetchColumn() >= 5) {
    sendError('Group is full (max 5 members)');
}

$stmt = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
$stmt->execute([$groupId, $uid]);
if ($stmt->fetch()) {
    sendError('Already a member of this group');
}

$db->prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)')->execute([$groupId, $uid]);

sendSuccess([], 'Joined group');
