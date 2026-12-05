<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../config/firebase.php';
require_once __DIR__ . '/../../utils/response.php';

$input   = json_decode(file_get_contents('php://input'), true);
$idToken = $input['id_token'] ?? '';

if (empty($idToken)) {
    sendError('id_token is required');
}

try {
    $claims = verifyFirebaseToken($idToken);
} catch (Throwable $e) {
    sendError('Invalid token: ' . $e->getMessage(), 401);
}

$uid   = $claims['sub'] ?? '';
$phone = $claims['phone_number'] ?? null;
$email = $claims['email'] ?? null;
$name  = trim((string)($claims['name'] ?? ''));
if ($uid === '') sendError('Invalid token: no subject', 401);

$db   = getDB();
$stmt = $db->prepare('SELECT id, name, email, phone FROM users WHERE id = ?');
$stmt->execute([$uid]);
$user = $stmt->fetch();

if (!$user) {
    $db->prepare('INSERT INTO users (id, phone, email, name) VALUES (?, ?, ?, ?)')
       ->execute([$uid, $phone, $email, $name !== '' ? mb_substr($name, 0, 100) : null]);
    sendSuccess(['uid' => $uid, 'is_new' => true, 'name' => $name, 'email' => $email], 'User created');
}

// Keep the contact details from the sign-in provider up to date.
if (($email && $email !== $user['email']) || ($phone && $phone !== $user['phone'])) {
    $db->prepare('UPDATE users SET email = COALESCE(?, email), phone = COALESCE(?, phone) WHERE id = ?')
       ->execute([$email, $phone, $uid]);
}

sendSuccess(['uid' => $uid, 'is_new' => false, 'name' => $user['name'], 'email' => $email ?? $user['email']], 'Token verified');
