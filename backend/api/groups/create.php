<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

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
if ((int) $stmt->fetchColumn() >= 5) {
    sendError('You can be in a maximum of 5 groups');
}

$db->prepare('INSERT INTO study_groups (name, exam, creator_id, firestore_id) VALUES (?, ?, ?, ?)')
   ->execute([$name, $exam, $uid, $firestoreId]);
$groupId = (int) $db->lastInsertId();

$db->prepare('INSERT INTO group_members (group_id, user_id) VALUES (?, ?)')->execute([$groupId, $uid]);

sendSuccess(['group_id' => $groupId], 'Group created');
