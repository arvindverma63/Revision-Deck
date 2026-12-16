<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/chat_meta.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);

$name        = trim($input['name'] ?? '');
$exam        = $input['exam'] ?? '';
$firestoreId = trim($input['firestore_id'] ?? '') ?: null;

if (empty($name)) {
    sendError('Group name is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT COUNT(*) FROM group_members WHERE user_id = ?');
$stmt->execute([$uid]);
if ((int) $stmt->fetchColumn() >= 20) {
    sendError('You can be in a maximum of 20 groups');
}

$inviteCode = generateInviteCode();
$db->prepare('INSERT INTO study_groups (name, exam, creator_id, firestore_id, invite_code) VALUES (?, ?, ?, ?, ?)')
   ->execute([$name, $exam, $uid, $firestoreId, $inviteCode]);
$groupId = (int) $db->lastInsertId();

$db->prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)')->execute([$groupId, $uid]);
initGroupRead($db, $groupId, $uid);

sendSuccess([
    'group_id'    => $groupId,
    'invite_code' => $inviteCode,
    'invite_link' => groupInviteUrl($inviteCode),
], 'Group created');
