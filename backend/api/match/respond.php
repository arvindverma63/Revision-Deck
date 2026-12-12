<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/notify.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true);
$fromUid  = trim((string) ($input['user_id'] ?? ''));
$action   = trim((string) ($input['action'] ?? ''));

if ($fromUid === '' || !in_array($action, ['accept', 'decline'], true)) {
    sendError('user_id and action (accept|decline) are required');
}

$db = getDB();
$stmt = $db->prepare(
    'SELECT id, status FROM matches
     WHERE user_id = ? AND matched_user_id = ?
     ORDER BY id DESC LIMIT 1'
);
$stmt->execute([$fromUid, $uid]);
$row = $stmt->fetch();

if (!$row) {
    sendError('Connection request not found', 404);
}

$newStatus = $action === 'accept' ? 'accepted' : 'rejected';
$db->prepare('UPDATE matches SET status = ? WHERE id = ?')->execute([$newStatus, $row['id']]);

markConnectRequestRead($db, $uid, $fromUid);
if ($action === 'accept' && $row['status'] !== 'accepted') {
    [$myName] = notifyUserLabel($db, $uid);
    notifyUser($db, $fromUid, 'connect_accepted', "$myName accepted your request",
        'You are now study partners. Say hi!', $uid, true);
}

sendSuccess(['status' => $newStatus], $action === 'accept' ? 'Connected!' : 'Request declined');
