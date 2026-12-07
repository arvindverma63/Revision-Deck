<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid    = authenticate();
$pollId = (int) ($_GET['poll_id'] ?? 0);
if ($pollId <= 0) sendError('poll_id is required');

$db = getDB();
$stmt = $db->prepare('SELECT group_id FROM group_polls WHERE id = ?');
$stmt->execute([$pollId]);
$row = $stmt->fetch();
if (!$row) sendError('Poll not found', 404);

assertGroupMember($db, (int) $row['group_id'], $uid);
$polls = loadPollsByIds($db, [$pollId], $uid);

sendSuccess(['poll' => $polls[$pollId] ?? null]);
