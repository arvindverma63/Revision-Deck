<?php
require_once __DIR__ . '/response.php';

const PRO_PLAN_AMOUNT_PAISE = 5000; // ₹50 (monthly)
const PRO_PLAN_CURRENCY     = 'INR';

/** Paid plans. Both unlock the same Pro features; yearly is cheaper per month. */
const PRO_PLANS = [
    'monthly' => ['paise' => 5000,  'days' => 30,  'name' => 'Monthly Standard'],
    'yearly'  => ['paise' => 39900, 'days' => 365, 'name' => 'Yearly Pro'],
];

function proPlan(string $key): array {
    return PRO_PLANS[$key] ?? PRO_PLANS['monthly'];
}

/** payments.plan was 'pro' before the yearly plan existed: treat it as monthly. */
function proPlanKey(?string $stored): string {
    return isset(PRO_PLANS[$stored ?? '']) ? $stored : 'monthly';
}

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
    $stmt = $db->prepare('SELECT id, user_id, status, plan FROM payments WHERE order_id = ?');
    $stmt->execute([$orderId]);
    $row = $stmt->fetch();
    if (!$row) return null;
    // Only extend Pro once per order (verify can be called again for the same order).
    if ($row['status'] === 'paid') return $row['user_id'];

    $planKey = proPlanKey($row['plan']);
    $days    = proPlan($planKey)['days'];
    $db->prepare(
        "UPDATE payments SET status = 'paid', payment_id = ?, paid_at = UTC_TIMESTAMP() WHERE id = ?"
    )->execute([$paymentId, $row['id']]);
    $sql = "UPDATE users
            SET is_pro = 1,
                pro_expires_at = DATE_ADD(
                    GREATEST(COALESCE(pro_expires_at, UTC_TIMESTAMP()), UTC_TIMESTAMP()),
                    INTERVAL $days DAY
                )%s
            WHERE id = ?";
    try {
        $db->prepare(sprintf($sql, ', pro_plan = ?'))->execute([$planKey, $row['user_id']]);
    } catch (PDOException $e) {
        $db->prepare(sprintf($sql, ''))->execute([$row['user_id']]); // before migration 025
    }
    return $row['user_id'];
}
