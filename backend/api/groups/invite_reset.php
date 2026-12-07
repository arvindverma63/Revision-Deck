<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$groupId = (int) ($input['group_id'] ?? 0);

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupCreator($db, $groupId, $uid);

$code = generateInviteCode();
$db->prepare('UPDATE study_groups SET invite_code = ? WHERE id = ?')->execute([$code, $groupId]);

sendSuccess([
    'invite_code' => $code,
    'invite_link' => groupInviteUrl($code),
], 'Invite link refreshed');
