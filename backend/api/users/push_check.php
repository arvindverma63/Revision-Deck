<?php
// GET  /api/users/push-check  → is push set up on the server, and does this account have a device registered?
// POST /api/users/push-check  → also sends a test notification to this account's phone.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/fcm.php';

$uid = authenticate();
$db  = getDB();

$sa = fcmServiceAccount();
$authOk = $sa !== null && fcmAccessToken($sa) !== null;
$st = $db->prepare('SELECT fcm_token FROM users WHERE id = ?');
$st->execute([$uid]);
$token = trim((string) $st->fetchColumn());

$out = [
    'server_configured' => $sa !== null,
    'server_auth_ok'    => $authOk,
    'device_registered' => $token !== '',
];

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $sent = $token !== '' && fcmSendToken($token, ['type' => 'push_test'], [
        'title' => 'RevisionDeck notifications work ✅',
        'body'  => 'You will get messages like this even when the app is closed.',
    ]);
    $out['sent']  = $sent;
    $out['error'] = $sent ? null : ($token === '' ? 'This phone has not registered for notifications yet.' : fcmLastError());
}

sendSuccess($out);
