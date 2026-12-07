<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true);
$groupId  = (int) ($input['group_id'] ?? 0);
$targetId = trim((string) ($input['user_id'] ?? ''));

if ($groupId <= 0 || $targetId === '') {
    sendError('group_id and user_id are required');
}

$db = getDB();
assertGroupCreator($db, $groupId, $uid);

$uStmt = $db->prepare(
    'SELECT id, name, avatar_url, exam, target_year, city, level, study_time, study_style, streak
     FROM users WHERE id = ?'
);
$uStmt->execute([$targetId]);
$user = $uStmt->fetch();
if (!$user) {
    sendError('User not found', 404);
}

$chk = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
$chk->execute([$groupId, $targetId]);
if ($chk->fetch()) {
    sendError('User is already a member of this group');
}

$cnt = $db->prepare('SELECT COUNT(*) FROM group_members WHERE group_id = ?');
$cnt->execute([$groupId]);
if ((int) $cnt->fetchColumn() >= 50) {
    sendError('Group is full (max 50 members)');
}

$db->prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)')->execute([$groupId, $targetId]);

sendSuccess([
    'member' => [
        'id'          => $user['id'],
        'name'        => $user['name'] ?: 'Student',
        'avatar_url'  => $user['avatar_url'] ?: null,
        'exam'        => $user['exam'] ?? '',
        'target_year' => $user['target_year'] !== null ? (int) $user['target_year'] : null,
        'city'        => $user['city'] ?: null,
        'level'       => $user['level'] ?? 'beginner',
        'study_time'  => $user['study_time'] ?: null,
        'study_style' => $user['study_style'] ?: null,
        'streak'      => (int) ($user['streak'] ?? 0),
        'is_creator'  => false,
        'has_story'   => false,
    ],
], 'Member added');
