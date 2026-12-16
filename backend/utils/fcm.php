<?php
// Pure-PHP Firebase Cloud Messaging (HTTP v1) client — no Composer SDK required.

function fcmBase64UrlEncode(string $data): string {
    return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
}

/**
 * Loads Firebase service account credentials from env (B64 or JSON) or firebase-credentials.json.
 */
function fcmServiceAccount(): ?array {
    $raw = '';
    $b64 = trim($_ENV['FIREBASE_SERVICE_ACCOUNT_B64'] ?? '');
    if ($b64 !== '') {
        $decoded = base64_decode($b64, true);
        if ($decoded !== false) $raw = $decoded;
    }
    if ($raw === '') {
        $raw = trim($_ENV['FIREBASE_SERVICE_ACCOUNT_JSON'] ?? '');
    }
    if ($raw === '') {
        $file = __DIR__ . '/../config/firebase-credentials.json';
        if (is_file($file)) {
            $raw = (string) file_get_contents($file);
        }
    }
    if ($raw === '') return null;

    $sa = json_decode($raw, true);
    if (!is_array($sa) || empty($sa['client_email']) || empty($sa['private_key'])) {
        return null;
    }
    return $sa;
}

function fcmConfigured(): bool {
    return fcmServiceAccount() !== null;
}

function fcmAccessToken(array $sa): ?string {
    $cacheFile = sys_get_temp_dir() . '/rd_fcm_token_' . md5($sa['client_email']) . '.json';
    if (is_file($cacheFile)) {
        $cached = json_decode((string) file_get_contents($cacheFile), true);
        if (is_array($cached) && !empty($cached['access_token']) && ($cached['expires_at'] ?? 0) > time() + 60) {
            return $cached['access_token'];
        }
    }

    $now = time();
    $header = fcmBase64UrlEncode(json_encode(['alg' => 'RS256', 'typ' => 'JWT']));
    $claims = fcmBase64UrlEncode(json_encode([
        'iss'   => $sa['client_email'],
        'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
        'aud'   => 'https://oauth2.googleapis.com/token',
        'iat'   => $now,
        'exp'   => $now + 3600,
    ]));

    $signature = '';
    if (!openssl_sign("$header.$claims", $signature, $sa['private_key'], OPENSSL_ALGO_SHA256)) {
        return null;
    }
    $jwt = "$header.$claims." . fcmBase64UrlEncode($signature);

    $ch = curl_init('https://oauth2.googleapis.com/token');
    curl_setopt_array($ch, [
        CURLOPT_POST           => true,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CONNECTTIMEOUT => 2,
        CURLOPT_TIMEOUT        => 3,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/x-www-form-urlencoded'],
        CURLOPT_POSTFIELDS     => http_build_query([
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion'  => $jwt,
        ]),
    ]);
    $resp = curl_exec($ch);
    $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($code !== 200 || !$resp) return null;
    $json = json_decode($resp, true);
    if (empty($json['access_token'])) return null;

    @file_put_contents($cacheFile, json_encode([
        'access_token' => $json['access_token'],
        'expires_at'   => $now + (int) ($json['expires_in'] ?? 3600),
    ]));
    return $json['access_token'];
}

function fcmPostMessage(array $message): bool {
    $sa = fcmServiceAccount();
    if ($sa === null) { $GLOBALS['fcmLastError'] = 'no service account configured'; return false; }

    $projectId = trim($sa['project_id'] ?? ($_ENV['FIREBASE_PROJECT_ID'] ?? ''));
    if ($projectId === '') { $GLOBALS['fcmLastError'] = 'no project id'; return false; }

    $token = fcmAccessToken($sa);
    if ($token === null) { $GLOBALS['fcmLastError'] = 'could not get a Google access token (bad key or server clock)'; return false; }

    $ch = curl_init("https://fcm.googleapis.com/v1/projects/$projectId/messages:send");
    curl_setopt_array($ch, [
        CURLOPT_POST           => true,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CONNECTTIMEOUT => 2,
        CURLOPT_TIMEOUT        => 3,
        CURLOPT_HTTPHEADER     => [
            "Authorization: Bearer $token",
            'Content-Type: application/json',
        ],
        CURLOPT_POSTFIELDS     => json_encode(['message' => $message]),
    ]);
    $resp = curl_exec($ch);
    $code = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    $err  = curl_error($ch);
    curl_close($ch);

    if ($code >= 200 && $code < 300) {
        $GLOBALS['fcmLastError'] = null;
        return true;
    }
    $GLOBALS['fcmLastError'] = $code === 0 ? "network: $err" : "HTTP $code " . mb_substr((string) $resp, 0, 300);
    // A token Firebase no longer knows (app uninstalled, data cleared) will never work again: forget it.
    if (!empty($message['token']) && ($code === 404 || str_contains((string) $resp, 'UNREGISTERED'))) {
        try {
            getDB()->prepare('UPDATE users SET fcm_token = NULL WHERE fcm_token = ?')->execute([$message['token']]);
        } catch (Throwable $e) {
        }
    }
    return false;
}

/** Why the last push failed (for the self-check endpoint). */
function fcmLastError(): ?string {
    return $GLOBALS['fcmLastError'] ?? null;
}

/**
 * Best-effort FCM data push to a topic for instant realtime client sync.
 */
function fcmSendTopic(string $topic, array $data, ?array $notification = null): bool {
    $stringData = [];
    foreach ($data as $k => $v) {
        $stringData[(string) $k] = (string) $v;
    }

    $android = ['priority' => 'HIGH'];
    if ($notification !== null) {
        $android['notification'] = ['channel_id' => 'chat_messages'];
    }

    $msg = [
        'topic'   => $topic,
        'data'    => $stringData,
        'android' => $android,
    ];
    if ($notification !== null) {
        $msg['notification'] = $notification;
    }

    return fcmPostMessage($msg);
}

/**
 * Best-effort FCM notification + data push directly to a user's device token.
 */
function fcmSendToken(string $deviceToken, array $data, ?array $notification = null): bool {
    $deviceToken = trim($deviceToken);
    if ($deviceToken === '') return false;

    $stringData = [];
    foreach ($data as $k => $v) {
        $stringData[(string) $k] = (string) $v;
    }

    $android = ['priority' => 'HIGH'];
    if ($notification !== null) {
        $android['notification'] = ['channel_id' => 'chat_messages'];
    }

    $msg = [
        'token'   => $deviceToken,
        'data'    => $stringData,
        'android' => $android,
    ];
    if ($notification !== null) {
        $msg['notification'] = $notification;
    }

    return fcmPostMessage($msg);
}
