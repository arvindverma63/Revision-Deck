<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/razorpay.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?? [];
$orderId   = trim((string) ($input['order_id'] ?? ''));
$paymentId = trim((string) ($input['payment_id'] ?? ''));
$signature = trim((string) ($input['signature'] ?? ''));

$db = getDB();

if ($orderId !== '' && $paymentId !== '' && $signature !== '') {
    if (!verifyRazorpaySignature($orderId, $paymentId, $signature)) {
        sendError('Invalid payment signature', 400);
    }
    markOrderPaid($db, $orderId, $paymentId);
} elseif ($orderId !== '') {
    $stmt = $db->prepare('SELECT status FROM payments WHERE order_id = ? AND user_id = ?');
    $stmt->execute([$orderId, $uid]);
    $row = $stmt->fetch();
    if ($row && $row['status'] !== 'paid') {
        $list = razorpayRequest('GET', "/orders/$orderId/payments");
        foreach (($list['items'] ?? []) as $p) {
            if (($p['status'] ?? '') === 'captured' || ($p['status'] ?? '') === 'authorized') {
                markOrderPaid($db, $orderId, $p['id']);
                break;
            }
        }
    }
}

$quota = getAiQuotaStatus($db, $uid);
sendSuccess(['is_pro' => $quota['is_pro'], 'ai_quota' => $quota]);
