<?php
require_once __DIR__ . '/../config/firebase.php';
require_once __DIR__ . '/../utils/response.php';
require_once __DIR__ . '/../utils/demo_auth.php';

define('TEST_UID', 'test_user_rd_2026');
define('TEST_TOKEN', 'RD_TEST_BYPASS_2026');

/**
 * Stops blocked accounts (admin panel → user → Block). The app shows a "blocked" screen on code account_blocked.
 */
function assertNotBlocked(string $uid): string {
    require_once __DIR__ . '/../config/database.php';
    try {
        $st = getDB()->prepare('SELECT blocked_at, blocked_reason FROM users WHERE id = ?');
        $st->execute([$uid]);
        $row = $st->fetch();
    } catch (Throwable $e) {
        return $uid;   // before migration 028
    }
    if ($row && !empty($row['blocked_at'])) {
        $reason = trim((string) ($row['blocked_reason'] ?? ''));
        sendResponse([
            'success' => false,
            'code'    => 'account_blocked',
            'error'   => 'Your account has been blocked' . ($reason !== '' ? ": $reason" : '.')
                         . ' If you think this is a mistake, write to us at revisiondeck.in/contact.',
        ], 403);
    }
    return $uid;
}

function authenticate(): string {
    $headers    = getallheaders();
    $authHeader = $headers['Authorization'] ?? $headers['authorization'] ?? '';

    if (!str_starts_with($authHeader, 'Bearer ')) {
        sendError('Authorization header missing or malformed', 401);
    }

    $idToken = substr($authHeader, 7);

    // Test mode bypass — no Firebase billing needed
    if ($idToken === TEST_TOKEN) {
        return assertNotBlocked(TEST_UID);
    }

    // Play Store reviewer / demo session token
    if (str_starts_with($idToken, 'rd_demo.')) {
        $demoUid = verifyDemoToken($idToken);
        if ($demoUid !== null) {
            return assertNotBlocked($demoUid);
        }
        sendError('Unauthorized: Reviewer session expired', 401);
    }

    try {
        $payload = verifyFirebaseToken($idToken);
    } catch (Throwable $e) {
        sendError('Unauthorized: ' . $e->getMessage(), 401);
    }
    return assertNotBlocked((string) $payload['sub']);
}
