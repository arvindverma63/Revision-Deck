<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../utils/razorpay.php';

header('Content-Type: text/html; charset=utf-8');

$token = trim((string) ($_GET['token'] ?? ''));
if ($token === '') {
    http_response_code(400);
    echo '<h2>Invalid payment session.</h2>';
    exit;
}

$db   = getDB();
$stmt = $db->prepare(
    'SELECT p.*, u.name, u.email, u.phone
     FROM payments p
     JOIN users u ON u.id = p.user_id
     WHERE p.checkout_token = ?'
);
$stmt->execute([$token]);
$row = $stmt->fetch();

if (!$row) {
    http_response_code(404);
    echo '<h2>Order not found.</h2>';
    exit;
}

if ($row['status'] === 'paid') {
    echo '<!doctype html><html><body style="font-family:sans-serif;text-align:center;padding:48px 20px;">'
       . '<h2>RevisionDeck Pro is active!</h2><p>You can close this page and return to the app.</p></body></html>';
    exit;
}

[$keyId] = razorpayKeys();
$appUrl      = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
$callbackUrl = "$appUrl/backend/api/payments/verify-callback?token=" . urlencode($token);
$cfg         = json_encode([
    'key'          => $keyId,
    'amount'       => (int) $row['amount_paise'],
    'currency'     => $row['currency'],
    'name'         => 'RevisionDeck Pro',
    'description'  => 'Unlimited AI Tutor, Decks & Group Quizzes',
    'order_id'     => $row['order_id'],
    'callback_url' => $callbackUrl,
    'prefill'      => [
        'name'    => $row['name'] ?: 'Student',
        'email'   => $row['email'] ?: '',
        'contact' => $row['phone'] ?: '',
    ],
    'theme'        => ['color' => '#2563EB'],
]);
$paise      = (int) $row['amount_paise'];
$priceLabel = '₹' . number_format($paise / 100, $paise % 100 ? 2 : 0);
?>
<!doctype html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>RevisionDeck Pro Checkout</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
           background: #F4F7FB; color: #222; margin: 0; padding: 32px 18px; text-align: center; }
    .card { max-width: 400px; margin: 36px auto; background: #fff; border-radius: 20px;
            padding: 28px 22px; box-shadow: 0 10px 30px rgba(0,0,0,0.07); }
    .btn { background: #3390EC; color: #fff; border: 0; border-radius: 14px; padding: 14px 22px;
           font-size: 16px; font-weight: 600; cursor: pointer; width: 100%; margin-top: 16px; }
    .sub { color: #666; font-size: 14px; line-height: 1.45; }
  </style>
  <script src="https://checkout.razorpay.com/v1/checkout.js"></script>
</head>
<body>
  <div class="card">
    <h2 style="margin-top:0;">RevisionDeck Pro</h2>
    <p class="sub"><?= htmlspecialchars($priceLabel) ?> · Unlock unlimited daily AI doubts, flashcards, deck scheduling, and group AI quizzes.</p>
    <button id="pay-btn" class="btn">Pay <?= htmlspecialchars($priceLabel) ?> with Razorpay</button>
  </div>
  <script>
    var options = <?= $cfg ?>;
    options.modal = {
      ondismiss: function() {
        document.querySelector('.sub').textContent = 'Checkout closed. Tap below to retry payment.';
      }
    };
    function openCheckout() {
      var rzp = new Razorpay(options);
      rzp.open();
    }
    document.getElementById('pay-btn').addEventListener('click', openCheckout);
    window.addEventListener('load', openCheckout);
  </script>
</body>
</html>
