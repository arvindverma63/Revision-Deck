<?php
require_once __DIR__ . '/response.php';

const PRO_PLAN_AMOUNT_PAISE = 19900; // ₹199
const PRO_PLAN_CURRENCY     = 'INR';

function razorpayKeys(): array {
    $id     = trim($_ENV['RAZORPAY_KEY_ID'] ?? '');
    $secret = trim($_ENV['RAZORPAY_KEY_SECRET'] ?? '');
    if ($id === '' || $secret === '') {
        sendError('Payments are not configured on the server yet', 503);
    }
    return [$id, $secret];
}

function razorpayRequest(string $method, string $path, ?array $body = null): array {
    [$keyId, $keySecret] = razorpayKeys();
    $ch = curl_init('https://api.razorpay.com/v1' . $path);
    $opts = [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_USERPWD        => "$keyId:$keySecret",
        CURLOPT_CONNECTTIMEOUT => 6,
        CURLOPT_TIMEOUT        => 15,
        CURLOPT_HTTPHEADER     => ['Content-Type: application/json'],
    ];
    if ($method === 'POST') {
        $opts[CURLOPT_POST]       = true;
        $opts[CURLOPT_POSTFIELDS] = json_encode($body ?? []);
    }
    curl_setopt_array($ch, $opts);
    $resp    = curl_exec($ch);
    $curlErr = curl_error($ch);
    $code    = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    $json = json_decode($resp ?: '', true);
    if ($code < 200 || $code >= 300 || !is_array($json)) {
        $msg = $json['error']['description'] ?? ($curlErr ?: 'Razorpay API error');
        sendError($msg, 422);
    }
    return $json;
}

function verifyRazorpaySignature(string $orderId, string $paymentId, string $signature): bool {
    [, $secret] = razorpayKeys();
    $expected = hash_hmac('sha256', "$orderId|$paymentId", $secret);
    return hash_equals($expected, $signature);
}

function markOrderPaid(PDO $db, string $orderId, string $paymentId): ?string {
    $stmt = $db->prepare('SELECT id, user_id, status FROM payments WHERE order_id = ?');
    $stmt->execute([$orderId]);
    $row = $stmt->fetch();
    if (!$row) return null;

    if ($row['status'] !== 'paid') {
        $db->prepare(
            "UPDATE payments SET status = 'paid', payment_id = ?, paid_at = UTC_TIMESTAMP() WHERE id = ?"
        )->execute([$paymentId, $row['id']]);
    }
    $db->prepare(
        "UPDATE users
         SET is_pro = 1,
             pro_expires_at = DATE_ADD(
                 GREATEST(COALESCE(pro_expires_at, UTC_TIMESTAMP()), UTC_TIMESTAMP()),
                 INTERVAL 30 DAY
             )
         WHERE id = ?"
    )->execute([$row['user_id']]);
    return $row['user_id'];
}
