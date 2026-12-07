<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true);
$pollId = (int) ($input['poll_id'] ?? 0);

if ($pollId <= 0) sendError('poll_id is required');

$db = getDB();
$stmt = $db->prepare('SELECT id, group_id, poll_type, allows_multiple FROM group_polls WHERE id = ?');
$stmt->execute([$pollId]);
$poll = $stmt->fetch();
if (!$poll) sendError('Poll not found', 404);

$groupId = (int) $poll['group_id'];
assertGroupMember($db, $groupId, $uid);

$optCountStmt = $db->prepare('SELECT COUNT(*) FROM group_poll_options WHERE poll_id = ?');
$optCountStmt->execute([$pollId]);
$optCount = (int) $optCountStmt->fetchColumn();

$rawIndices = $input['opt_indices'] ?? (isset($input['opt_index']) ? [$input['opt_index']] : []);
if (!is_array($rawIndices)) sendError('opt_indices must be an array');

$indices = [];
foreach ($rawIndices as $v) {
    if (is_numeric($v)) {
        $i = (int) $v;
        if ($i >= 0 && $i < $optCount) $indices[$i] = $i;
    }
}
$indices = array_values($indices);

$isQuiz = $poll['poll_type'] === 'quiz';
$allowsMultiple = !$isQuiz && !empty($poll['allows_multiple']);

if ($isQuiz) {
    $existingStmt = $db->prepare('SELECT opt_index FROM group_poll_votes WHERE poll_id = ? AND user_id = ?');
    $existingStmt->execute([$pollId, $uid]);
    if ($existingStmt->fetch()) {
        // Already answered: return current poll state without changing the answer.
        $polls = loadPollsByIds($db, [$pollId], $uid);
        sendSuccess(['poll' => $polls[$pollId] ?? null], 'Quiz already answered');
    }
    if (count($indices) !== 1) sendError('Select one option');
    $db->prepare('INSERT INTO group_poll_votes (poll_id, user_id, opt_index, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP())')
       ->execute([$pollId, $uid, $indices[0]]);
} elseif ($allowsMultiple) {
    if (isset($input['opt_index']) && !isset($input['opt_indices']) && count($indices) === 1) {
        // Toggle single option in multi-choice mode.
        $idx = $indices[0];
        $chk = $db->prepare('SELECT id FROM group_poll_votes WHERE poll_id = ? AND user_id = ? AND opt_index = ?');
        $chk->execute([$pollId, $uid, $idx]);
        if ($chk->fetch()) {
            $db->prepare('DELETE FROM group_poll_votes WHERE poll_id = ? AND user_id = ? AND opt_index = ?')
               ->execute([$pollId, $uid, $idx]);
        } else {
            $db->prepare('INSERT INTO group_poll_votes (poll_id, user_id, opt_index, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP())')
               ->execute([$pollId, $uid, $idx]);
        }
    } else {
        $db->prepare('DELETE FROM group_poll_votes WHERE poll_id = ? AND user_id = ?')->execute([$pollId, $uid]);
        $ins = $db->prepare('INSERT INTO group_poll_votes (poll_id, user_id, opt_index, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP())');
        foreach ($indices as $idx) {
            $ins->execute([$pollId, $uid, $idx]);
        }
    }
} else {
    // Single-choice poll: tapping the currently selected option retracts the vote; otherwise switches.
    $curStmt = $db->prepare('SELECT opt_index FROM group_poll_votes WHERE poll_id = ? AND user_id = ?');
    $curStmt->execute([$pollId, $uid]);
    $current = array_map('intval', $curStmt->fetchAll(PDO::FETCH_COLUMN));

    $db->prepare('DELETE FROM group_poll_votes WHERE poll_id = ? AND user_id = ?')->execute([$pollId, $uid]);
    if (count($indices) === 1 && !in_array($indices[0], $current, true)) {
        $db->prepare('INSERT INTO group_poll_votes (poll_id, user_id, opt_index, created_at) VALUES (?, ?, ?, UTC_TIMESTAMP())')
           ->execute([$pollId, $uid, $indices[0]]);
    }
}

$polls = loadPollsByIds($db, [$pollId], $uid);
fcmSendTopic("group_$groupId", [
    'type'     => 'group_poll_vote',
    'group_id' => (string) $groupId,
    'poll_id'  => (string) $pollId,
]);

sendSuccess(['poll' => $polls[$pollId] ?? null], 'Vote updated');
