<?php
/**
 * Signed session tokens for Play Console / Reviewer demo access.
 */

function demoAuthSecret(): string {
    $jwt = trim((string) ($_ENV['JWT_SECRET'] ?? ''));
    if ($jwt !== '') return $jwt;
    $db = trim((string) ($_ENV['DB_PASS'] ?? ''));
    if ($db !== '') return hash('sha256', 'rd_demo_fallback_' . $db);
    return '';
}

function demoBase64UrlEncode(string $raw): string {
    return rtrim(strtr(base64_encode($raw), '+/', '-_'), '=');
}

function demoBase64UrlDecode(string $encoded): string {
    $pad = strlen($encoded) % 4;
    if ($pad > 0) $encoded .= str_repeat('=', 4 - $pad);
    return (string) base64_decode(strtr($encoded, '-_', '+/'), true);
}

function issueDemoToken(string $uid, int $ttlSeconds = 2592000): string {
    $secret = demoAuthSecret();
    if ($secret === '') {
        throw new RuntimeException('Server token secret not configured');
    }
    $now = time();
    $payload = demoBase64UrlEncode(json_encode([
        'sub' => $uid,
        'iat' => $now,
        'exp' => $now + $ttlSeconds,
    ], JSON_THROW_ON_ERROR));
    $sig = demoBase64UrlEncode(hash_hmac('sha256', $payload, $secret, true));
    return "rd_demo.$payload.$sig";
}

function verifyDemoToken(string $token): ?string {
    if (!str_starts_with($token, 'rd_demo.')) {
        return null;
    }
    $parts = explode('.', $token);
    if (count($parts) !== 3) {
        return null;
    }
    $secret = demoAuthSecret();
    if ($secret === '') {
        return null;
    }
    [, $payloadB64, $sigB64] = $parts;
    $expectedSig = demoBase64UrlEncode(hash_hmac('sha256', $payloadB64, $secret, true));
    if (!hash_equals($expectedSig, $sigB64)) {
        return null;
    }
    $json = demoBase64UrlDecode($payloadB64);
    $data = json_decode($json, true);
    if (!is_array($data)) {
        return null;
    }
    $sub = trim((string) ($data['sub'] ?? ''));
    $exp = (int) ($data['exp'] ?? 0);
    if ($sub === '' || $exp < time()) {
        return null;
    }
    return $sub;
}
