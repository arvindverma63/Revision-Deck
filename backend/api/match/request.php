<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/notify.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);
$toUid = trim((string) ($input['matched_user_id'] ?? ''));

if ($toUid === '') {
    sendError('matched_user_id is required');
}
if ($toUid === $uid) {
    sendError('Cannot send request to yourself');
}

$db = getDB();

$stmt = $db->prepare('SELECT id FROM users WHERE id = ?');
$stmt->execute([$toUid]);
if (!$stmt->fetch()) {
    sendError('User not found', 404);
}

$stmt = $db->prepare(
    'SELECT id, user_id, matched_user_id, status FROM matches
     WHERE (user_id = ? AND matched_user_id = ?)
        OR (user_id = ? AND matched_user_id = ?)
     ORDER BY id DESC LIMIT 1'
);
$stmt->execute([$uid, $toUid, $toUid, $uid]);
$existing = $stmt->fetch();

[$myName, $myExam] = notifyUserLabel($db, $uid);
$notifyRequest = function () use ($db, $toUid, $uid, $myName, $myExam) {
    notifyUser($db, $toUid, 'connect_request', "$myName wants to connect",
        ($myExam !== '' ? "Preparing for $myExam · " : '') . 'Accept to chat and study together.', $uid, true);
};

if ($existing) {
    // If the other user already sent us a request, mutual Connect accepts it automatically.
    if ($existing['user_id'] === $toUid && $existing['status'] === 'pending') {
        $db->prepare('UPDATE matches SET status = ? WHERE id = ?')->execute(['accepted', $existing['id']]);
        markConnectRequestRead($db, $uid, $toUid);
        notifyUser($db, $toUid, 'connect_accepted', "$myName accepted your request",
            'You are now study partners. Say hi!', $uid, true);
        sendSuccess(['status' => 'accepted'], 'You are now connected!');
    }
    if ($existing['status'] === 'rejected') {
        $db->prepare('UPDATE matches SET user_id = ?, matched_user_id = ?, status = ? WHERE id = ?')
           ->execute([$uid, $toUid, 'pending', $existing['id']]);
        $notifyRequest();
        sendSuccess(['status' => 'pending'], 'Connection request sent');
    }
    sendSuccess(['status' => $existing['status']], 'Connection already ' . $existing['status']);
}

$db->prepare('INSERT INTO matches (user_id, matched_user_id, score, status) VALUES (?, ?, 0, ?)')
   ->execute([$uid, $toUid, 'pending']);
$notifyRequest();

sendSuccess(['status' => 'pending'], 'Connection request sent');
