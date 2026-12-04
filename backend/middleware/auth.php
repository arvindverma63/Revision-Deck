<?php
require_once __DIR__ . '/../config/firebase.php';
require_once __DIR__ . '/../utils/response.php';

function authenticate(): string {
    $headers = getallheaders();
    $authHeader = $headers['Authorization'] ?? $headers['authorization'] ?? '';

    if (!str_starts_with($authHeader, 'Bearer ')) {
        sendError('Authorization header missing or malformed', 401);
    }

    $idToken = substr($authHeader, 7);

    try {
        $verifiedToken = getFirebaseAuth()->verifyIdToken($idToken);
        return $verifiedToken->claims()->get('sub'); // Firebase UID
    } catch (Throwable $e) {
        sendError('Unauthorized: ' . $e->getMessage(), 401);
    }
}
