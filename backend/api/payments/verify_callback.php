<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../utils/razorpay.php';

header('Content-Type: text/html; charset=utf-8');

$orderId   = trim((string) ($_POST['razorpay_order_id'] ?? ($_GET['razorpay_order_id'] ?? '')));
$paymentId = trim((string) ($_POST['razorpay_payment_id'] ?? ($_GET['razorpay_payment_id'] ?? '')));
$signature = trim((string) ($_POST['razorpay_signature'] ?? ($_GET['razorpay_signature'] ?? '')));

$ok = false;
if ($orderId !== '' && $paymentId !== '' && $signature !== '' && verifyRazorpaySignature($orderId, $paymentId, $signature)) {
    $uid = markOrderPaid(getDB(), $orderId, $paymentId);
    $ok  = ($uid !== null);
}
?>
<!doctype html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title><?= $ok ? 'Payment Successful' : 'Payment Verification Failed' ?></title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
           background: #F4F7FB; color: #222; margin: 0; padding: 32px 18px; text-align: center; }
    .card { max-width: 400px; margin: 48px auto; background: #fff; border-radius: 20px;
            padding: 30px 22px; box-shadow: 0 10px 30px rgba(0,0,0,0.07); }
    .badge { width: 56px; height: 56px; border-radius: 50%; margin: 0 auto 14px; display: flex;
             align-items: center; justify-content: center; font-size: 28px; color: #fff;
             background: <?= $ok ? '#4FAE4E' : '#E53935' ?>; }
    .sub { color: #666; font-size: 14.5px; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="card">
    <div class="badge"><?= $ok ? '✓' : '!' ?></div>
    <h2 style="margin:0 0 8px;"><?= $ok ? 'RevisionDeck Pro Unlocked!' : 'Payment not verified' ?></h2>
    <p class="sub">
      <?= $ok
          ? 'Your account now has unlimited daily AI access. Return to the RevisionDeck app — your Pro status will update automatically.'
          : 'We could not verify this payment signature. Please return to the app and tap Check status or try again.' ?>
    </p>
  </div>
</body>
</html>
