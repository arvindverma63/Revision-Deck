<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);

$groupId      = (int) ($input['group_id'] ?? 0);
$content      = trim($input['content'] ?? '');
$hoursStudied = (float) ($input['hours_studied'] ?? 0);

if (!$groupId) {
    sendError('group_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
$stmt->execute([$groupId, $uid]);
if (!$stmt->fetch()) {
    sendError('Not a member of this group', 403);
}

$stmt = $db->prepare('SELECT id FROM checkins WHERE user_id = ? AND group_id = ? AND date = CURRENT_DATE');
$stmt->execute([$uid, $groupId]);
if ($stmt->fetch()) {
    sendError('Already checked in today for this group');
}

$db->prepare('INSERT INTO checkins (user_id, group_id, content, hours_studied) VALUES (?, ?, ?, ?)')
   ->execute([$uid, $groupId, $content, $hoursStudied]);

$db->prepare('UPDATE users SET streak = streak + 1, last_active = NOW() WHERE id = ?')->execute([$uid]);

sendSuccess([], 'Check-in recorded');
