<?php
// Admin panel auth: one shared password (ADMIN_PASSWORD in .env) exchanged for a
// short-lived HMAC-signed token. Changing the password invalidates all tokens.
require_once __DIR__ . '/../config/env.php';
require_once __DIR__ . '/../utils/response.php';

loadEnv(__DIR__ . '/../.env');

const ADMIN_TOKEN_TTL = 12 * 3600;

function adminSecret(): string {
    $pw = (string) ($_ENV['ADMIN_PASSWORD'] ?? '');
    if (strlen($pw) < 8) {
        sendError('Admin panel is not configured (set the ADMIN_PASSWORD secret, min 8 characters).', 503);
    }
    return $pw;
}

function adminB64(string $s): string {
    return rtrim(strtr(base64_encode($s), '+/', '-_'), '=');
}

function adminSign(string $payload): string {
    return adminB64(hash_hmac('sha256', $payload, adminSecret() . '|' . ($_ENV['JWT_SECRET'] ?? ''), true));
}

function issueAdminToken(): array {
    $exp     = time() + ADMIN_TOKEN_TTL;
    $payload = adminB64(json_encode(['role' => 'admin', 'exp' => $exp]));
    return ['token' => $payload . '.' . adminSign($payload), 'expires_at' => gmdate('c', $exp)];
}

function requireAdmin(): void {
    adminSecret();
    $headers = function_exists('getallheaders') ? getallheaders() : [];
    $auth    = $headers['Authorization'] ?? $headers['authorization'] ?? ($_SERVER['HTTP_AUTHORIZATION'] ?? '');
    if (!str_starts_with($auth, 'Bearer ')) sendError('Admin login required', 401);

    $parts = explode('.', substr($auth, 7));
    if (count($parts) !== 2 || !hash_equals(adminSign($parts[0]), $parts[1])) {
        sendError('Invalid admin session', 401);
    }
    $claims = json_decode(base64_decode(strtr($parts[0], '-_', '+/')), true);
    if (($claims['role'] ?? '') !== 'admin' || ($claims['exp'] ?? 0) < time()) {
        sendError('Admin session expired, log in again', 401);
    }
}

/** Runs a query and returns all rows, or $fallback if the table/column is missing. */
function adminRows(PDO $db, string $sql, array $params = [], array $fallback = []): array {
    try {
        $st = $db->prepare($sql);
        $st->execute($params);
        return $st->fetchAll();
    } catch (Throwable $e) {
        return $fallback;
    }
}

function adminScalar(PDO $db, string $sql, array $params = [], $fallback = 0) {
    try {
        $st = $db->prepare($sql);
        $st->execute($params);
        $v = $st->fetchColumn();
        return $v === false || $v === null ? $fallback : $v;
    } catch (Throwable $e) {
        return $fallback;
    }
}

const ADMIN_PRO_SQL = '(u.is_pro = 1 AND (u.pro_expires_at IS NULL OR u.pro_expires_at > UTC_TIMESTAMP()))';
