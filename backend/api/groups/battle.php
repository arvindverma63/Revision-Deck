<?php
// POST /api/groups/battle { group_id, topic, count (5-10) }  — Pro: start a quiz battle in a group.
// Posts a battle banner plus [count] AI quiz questions into the chat; correct answers score on the weekly leaderboard.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mcq.php';
require_once __DIR__ . '/../../utils/fcm.php';

@set_time_limit(120);
$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true) ?? [];
$groupId = (int) ($input['group_id'] ?? 0);
$topic   = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 120);
$count   = max(5, min(10, (int) ($input['count'] ?? 5)));
if ($groupId <= 0) sendError('group_id is required');

$db = getDB();
assertGroupMember($db, $groupId, $uid);
requirePro($db, $uid, 'Quiz battles');
assertAiQuota($db, $uid, 'quiz', $count);

$g = $db->prepare('SELECT exam FROM study_groups WHERE id = ?');
$g->execute([$groupId]);
$profile = loadAspirant($db, $uid);
$exam = trim((string) ($g->fetchColumn() ?: '')) ?: ($profile['exam'] ?? 'General');

try {
    $questions = generateMcqs($profile, $exam, $topic, '', $count, [], 'These are for a fast group quiz battle: keep questions short and crisp.');
} catch (RuntimeException $e) {
    sendError($e->getMessage(), 422);
}

$userName = resolveSenderName($db, $uid, '');
$banner = "⚔️ Quiz battle started by $userName: " . ($topic !== '' ? $topic : $exam) . ' · ' . count($questions)
    . ' questions. Every correct answer = 10 points on this week\'s leaderboard!';

$db->beginTransaction();
try {
    $msgIns = $db->prepare('INSERT INTO group_messages (group_id, user_id, user_name, message, msg_type, poll_id, created_at)
                            VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())');
    $msgIns->execute([$groupId, $uid, $userName, $banner, 'battle', null]);
    $pollIns = $db->prepare('INSERT INTO group_polls (group_id, created_by, question, poll_type, allows_multiple, correct_option, explanation, created_at)
                             VALUES (?, ?, ?, \'quiz\', 0, ?, ?, UTC_TIMESTAMP())');
    $optIns  = $db->prepare('INSERT INTO group_poll_options (poll_id, opt_index, opt_text) VALUES (?, ?, ?)');
    foreach ($questions as $i => $q) {
        $text = 'Q' . ($i + 1) . '. ' . $q['question'];
        $pollIns->execute([$groupId, $uid, mb_substr($text, 0, 500), $q['correct_option'], $q['explanation'] ?: null]);
        $pollId = (int) $db->lastInsertId();
        foreach ($q['options'] as $idx => $opt) $optIns->execute([$pollId, $idx, $opt]);
        $msgIns->execute([$groupId, $uid, $userName, mb_substr($text, 0, 500), 'quiz', $pollId]);
    }
    $db->commit();
} catch (Throwable $e) {
    $db->rollBack();
    sendError('Could not start the battle: ' . $e->getMessage(), 500);
}

$quota = recordAiUsage($db, $uid, 'quiz', count($questions));
fcmSendTopic("group_$groupId", [
    'type'      => 'group_chat',
    'group_id'  => (string) $groupId,
    'msg_type'  => 'text',
    'user_id'   => $uid,
    'user_name' => $userName,
    'message'   => $banner,
]);

sendSuccess(['questions' => count($questions), 'ai_quota' => $quota], 'Quiz battle started');
