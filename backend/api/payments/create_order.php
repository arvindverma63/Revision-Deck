<?php
// POST /api/payments/create-order  { plan?: "monthly" | "yearly" }
// Monthly Standard ₹50 / 30 days, Yearly Pro ₹399 / 365 days. A Pro user may still buy the yearly plan;
// the days are added on top of the current expiry.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/razorpay.php';

$uid   = authenticate();
$db    = getDB();
$input = json_decode(file_get_contents('php://input'), true) ?? [];
$planKey = ($input['plan'] ?? 'monthly') === 'yearly' ? 'yearly' : 'monthly';
$plan    = proPlan($planKey);

if ($planKey === 'monthly' && isUserPro($db, $uid)) {
    sendSuccess(['already_pro' => true], 'You already have RevisionDeck Pro');
}

[$keyId] = razorpayKeys();
$receipt = 'rd_' . substr(md5($uid), 0, 12) . '_' . time();
$order   = razorpayRequest('POST', '/orders', [
    'amount'   => $plan['paise'],
    'currency' => PRO_PLAN_CURRENCY,
    'receipt'  => $receipt,
    'notes'    => ['user_id' => $uid, 'plan' => $planKey],
]);

$orderId = $order['id'] ?? '';
if ($orderId === '') {
    sendError('Could not create payment order', 422);
}

$token = bin2hex(random_bytes(24));
$db->prepare(
    "INSERT INTO payments (user_id, order_id, checkout_token, amount_paise, currency, plan, status, created_at)
     VALUES (?, ?, ?, ?, ?, ?, 'created', UTC_TIMESTAMP())"
)->execute([$uid, $orderId, $token, $plan['paise'], PRO_PLAN_CURRENCY, $planKey]);

$appUrl = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
sendSuccess([
    'already_pro'  => false,
    'plan'         => $planKey,
    'plan_name'    => $plan['name'],
    'key_id'       => $keyId,
    'order_id'     => $orderId,
    'amount'       => $plan['paise'],
    'currency'     => PRO_PLAN_CURRENCY,
    'checkout_url' => "$appUrl/backend/api/payments/checkout?token=$token",
], 'Order created');
