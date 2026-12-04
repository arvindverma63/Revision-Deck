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
    $verifiedToken = getFirebaseAuth()->verifyIdToken($idToken);
    $uid   = $verifiedToken->claims()->get('sub');
    $phone = $verifiedToken->claims()->get('phone_number');

    $db   = getDB();
    $stmt = $db->prepare('SELECT id, name FROM users WHERE id = ?');
    $stmt->execute([$uid]);
    $user = $stmt->fetch();

    if (!$user) {
        $db->prepare('INSERT INTO users (id, phone) VALUES (?, ?)')->execute([$uid, $phone]);
        sendSuccess(['uid' => $uid, 'is_new' => true], 'User created');
    }

    sendSuccess(['uid' => $uid, 'is_new' => false, 'name' => $user['name']], 'Token verified');
} catch (Throwable $e) {
    sendError('Invalid token: ' . $e->getMessage(), 401);
}
