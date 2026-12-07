<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/razorpay.php';

$uid = authenticate();
$db  = getDB();

if (isUserPro($db, $uid)) {
    sendSuccess(['already_pro' => true], 'You already have RevisionDeck Pro');
}

[$keyId] = razorpayKeys();
$receipt = 'rd_' . substr(md5($uid), 0, 12) . '_' . time();
$order   = razorpayRequest('POST', '/orders', [
    'amount'   => PRO_PLAN_AMOUNT_PAISE,
    'currency' => PRO_PLAN_CURRENCY,
    'receipt'  => $receipt,
    'notes'    => ['user_id' => $uid, 'plan' => 'pro'],
]);

$orderId = $order['id'] ?? '';
if ($orderId === '') {
    sendError('Could not create payment order', 422);
}

$token = bin2hex(random_bytes(24));
$db->prepare(
    "INSERT INTO payments (user_id, order_id, checkout_token, amount_paise, currency, plan, status, created_at)
     VALUES (?, ?, ?, ?, ?, 'pro', 'created', UTC_TIMESTAMP())"
)->execute([$uid, $orderId, $token, PRO_PLAN_AMOUNT_PAISE, PRO_PLAN_CURRENCY]);

$appUrl = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
sendSuccess([
    'already_pro'  => false,
    'key_id'       => $keyId,
    'order_id'     => $orderId,
    'amount'       => PRO_PLAN_AMOUNT_PAISE,
    'currency'     => PRO_PLAN_CURRENCY,
    'checkout_url' => "$appUrl/backend/api/payments/checkout?token=$token",
], 'Order created');
