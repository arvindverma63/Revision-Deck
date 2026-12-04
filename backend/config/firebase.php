<?php
// Firebase ID token verification — pure PHP, no SDK required.

function base64UrlDecode(string $input): string {
    $remainder = strlen($input) % 4;
    if ($remainder) $input .= str_repeat('=', 4 - $remainder);
    return base64_decode(strtr($input, '-_', '+/'));
}

function getGooglePublicKeys(): array {
    $cache = sys_get_temp_dir() . '/firebase_pubkeys.json';

    if (file_exists($cache) && (time() - filemtime($cache)) < 3600) {
        return json_decode(file_get_contents($cache), true);
    }

    $json = file_get_contents(
        'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com'
    );
    file_put_contents($cache, $json);
    return json_decode($json, true);
}

function verifyFirebaseToken(string $idToken): array {
    $parts = explode('.', $idToken);
    if (count($parts) !== 3) {
        throw new RuntimeException('Invalid JWT format');
    }

    [$headerB64, $payloadB64, $signatureB64] = $parts;

    $header = json_decode(base64UrlDecode($headerB64), true);
    $kid    = $header['kid'] ?? throw new RuntimeException('Missing kid in JWT header');

    $keys = getGooglePublicKeys();
    if (!isset($keys[$kid])) {
        throw new RuntimeException('Public key not found for kid: ' . $kid);
    }

    $pubKey = openssl_pkey_get_public($keys[$kid]);
    if (!$pubKey) {
        throw new RuntimeException('Failed to parse Google public key');
    }

    $result = openssl_verify(
        "$headerB64.$payloadB64",
        base64UrlDecode($signatureB64),
        $pubKey,
        OPENSSL_ALGO_SHA256
    );

    if ($result !== 1) {
        throw new RuntimeException('JWT signature verification failed');
    }

    $payload   = json_decode(base64UrlDecode($payloadB64), true);
    $projectId = $_ENV['FIREBASE_PROJECT_ID'] ?? '';

    if (($payload['aud'] ?? '') !== $projectId) {
        throw new RuntimeException('Invalid JWT audience');
    }
    if (($payload['iss'] ?? '') !== "https://securetoken.google.com/$projectId") {
        throw new RuntimeException('Invalid JWT issuer');
    }
    if (($payload['exp'] ?? 0) < time()) {
        throw new RuntimeException('JWT has expired');
    }

    return $payload;
}
