<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid        = authenticate();
$input      = json_decode(file_get_contents('php://input'), true);
$groupId    = (int) ($input['group_id'] ?? 0);
$rawCode    = trim((string) ($input['invite_code'] ?? ($input['invite_link'] ?? '')));
$inviteCode = parseInviteCode($rawCode);

if (!$groupId && $inviteCode === '') {
    sendError('group_id or invite_code is required');
}

$db = getDB();
if ($inviteCode !== '') {
    $stmt = $db->prepare('SELECT * FROM study_groups WHERE invite_code = ?');
    $stmt->execute([$inviteCode]);
} else {
    $stmt = $db->prepare('SELECT * FROM study_groups WHERE id = ?');
    $stmt->execute([$groupId]);
}
$group = $stmt->fetch();
if (!$group) {
    sendError('Group not found or invite link expired', 404);
}

$groupId = (int) $group['id'];

$stmt = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
$stmt->execute([$groupId, $uid]);
if ($stmt->fetch()) {
    sendError('Already a member of this group');
}

$stmt = $db->prepare('SELECT COUNT(*) FROM group_members WHERE group_id = ?');
$stmt->execute([$groupId]);
if ((int) $stmt->fetchColumn() >= 50) {
    sendError('Group is full (max 50 members)');
}

$db->prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)')->execute([$groupId, $uid]);

$cntStmt = $db->prepare('SELECT COUNT(*) FROM group_members WHERE group_id = ?');
$cntStmt->execute([$groupId]);
$memberCount = (int) $cntStmt->fetchColumn();
$code = ensureGroupInviteCode($db, $groupId, $group['invite_code'] ?? null);

sendSuccess([
    'group' => [
        'id'           => $groupId,
        'name'         => $group['name'],
        'exam'         => $group['exam'] ?? '',
        'creator_id'   => $group['creator_id'] ?? '',
        'avatar_url'   => $group['avatar_url'] ?: null,
        'invite_code'  => $code,
        'invite_link'  => groupInviteUrl($code),
        'streak'       => (int) ($group['streak'] ?? 0),
        'member_count' => $memberCount,
    ],
], 'Joined group');
