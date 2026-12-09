<?php
require_once __DIR__ . '/../../middleware/admin.php';

$input = json_decode(file_get_contents('php://input'), true) ?: [];
$given = (string) ($input['password'] ?? '');
$real  = adminSecret();

if ($given === '' || !hash_equals($real, $given)) {
    sleep(1); // slow down guessing
    sendError('Wrong password', 401);
}

sendSuccess(issueAdminToken(), 'Logged in');
