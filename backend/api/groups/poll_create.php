<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid     = authenticate();
$input   = json_decode(file_get_contents('php://input'), true);
$groupId = (int) ($input['group_id'] ?? 0);
$question = trim((string) ($input['question'] ?? ''));
$pollType = ($input['poll_type'] ?? 'poll') === 'quiz' ? 'quiz' : 'poll';
$allowsMultiple = $pollType === 'poll' && !empty($input['allows_multiple']);
$explanation = trim((string) ($input['explanation'] ?? ''));
$rawOpts = $input['options'] ?? [];

if ($groupId <= 0) sendError('group_id is required');
if ($question === '') sendError('Question is required');
if (mb_strlen($question, 'UTF-8') > 500) sendError('Question is too long (max 500 characters)');
if (!is_array($rawOpts)) sendError('Options must be a list');

$options = [];
foreach ($rawOpts as $opt) {
    $t = trim((string) $opt);
    if ($t !== '') $options[] = mb_substr($t, 0, 200);
}
if (count($options) < 2 || count($options) > 6) {
    sendError('Provide between 2 and 6 non-empty options');
}

$correctOption = null;
if ($pollType === 'quiz') {
    if (!isset($input['correct_option']) || !is_numeric($input['correct_option'])) {
        sendError('Select the correct option for a quiz');
    }
    $correctOption = (int) $input['correct_option'];
    if ($correctOption < 0 || $correctOption >= count($options)) {
        sendError('correct_option is out of range');
    }
}

$db = getDB();
assertGroupMember($db, $groupId, $uid);
$userName = resolveSenderName($db, $uid, (string) ($input['user_name'] ?? ''));

$db->beginTransaction();
try {
    $db->prepare(
        'INSERT INTO group_polls (group_id, created_by, question, poll_type, allows_multiple, correct_option, explanation, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
    )->execute([
        $groupId,
        $uid,
        $question,
        $pollType,
        $allowsMultiple ? 1 : 0,
        $correctOption,
        $explanation !== '' ? mb_substr($explanation, 0, 1000) : null,
    ]);
    $pollId = (int) $db->lastInsertId();

    $optStmt = $db->prepare('INSERT INTO group_poll_options (poll_id, opt_index, opt_text) VALUES (?, ?, ?)');
    foreach ($options as $idx => $text) {
        $optStmt->execute([$pollId, $idx, $text]);
    }

    $db->prepare(
        'INSERT INTO group_messages (group_id, user_id, user_name, message, msg_type, poll_id, created_at)
         VALUES (?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())'
    )->execute([$groupId, $uid, $userName, $question, $pollType, $pollId]);
    $msgId = (int) $db->lastInsertId();
    $db->commit();
} catch (Throwable $e) {
    $db->rollBack();
    sendError('Could not create poll: ' . $e->getMessage(), 500);
}

$rowStmt = $db->prepare('SELECT ' . groupMessageSelectCols() . ' FROM group_messages WHERE id = ?');
$rowStmt->execute([$msgId]);
$row = $rowStmt->fetch();
$polls = loadPollsByIds($db, [$pollId], $uid);
$avatars = loadUserAvatarsByIds($db, [$uid]);
$msg = formatGroupMessageRow($row, $polls[$pollId] ?? null, $avatars[$uid] ?? null);

$fcmPushed = fcmSendTopic("group_$groupId", [
    'type'       => 'group_chat',
    'group_id'   => (string) $groupId,
    'message_id' => (string) $msg['id'],
    'msg_type'   => $pollType,
    'poll_id'    => (string) $pollId,
    'user_id'    => $msg['user_id'],
    'user_name'  => $msg['user_name'],
    'message'    => $msg['message'],
    'created_at' => $msg['created_at'],
]);

sendSuccess([
    'message'    => $msg,
    'fcm_pushed' => $fcmPushed,
], 'Poll created');
