<?php
require_once __DIR__ . '/../config/firebase.php';
require_once __DIR__ . '/../utils/response.php';
require_once __DIR__ . '/../utils/demo_auth.php';

define('TEST_UID', 'test_user_rd_2026');
define('TEST_TOKEN', 'RD_TEST_BYPASS_2026');

function authenticate(): string {
    $headers    = getallheaders();
    $authHeader = $headers['Authorization'] ?? $headers['authorization'] ?? '';

    if (!str_starts_with($authHeader, 'Bearer ')) {
        sendError('Authorization header missing or malformed', 401);
    }

    $idToken = substr($authHeader, 7);

    // Test mode bypass — no Firebase billing needed
    if ($idToken === TEST_TOKEN) {
        return TEST_UID;
    }

    // Play Store reviewer / demo session token
    if (str_starts_with($idToken, 'rd_demo.')) {
        $demoUid = verifyDemoToken($idToken);
        if ($demoUid !== null) {
            return $demoUid;
        }
        sendError('Unauthorized: Reviewer session expired', 401);
    }

    try {
        $payload = verifyFirebaseToken($idToken);
        return $payload['sub'];
    } catch (Throwable $e) {
        sendError('Unauthorized: ' . $e->getMessage(), 401);
    }
}
