<?php
require __DIR__ . '/_inc/layout.php';
page_start(['title' => 'Refund & cancellation policy', 'desc' => 'Refund and cancellation policy for RevisionDeck Pro.', 'path' => '/refund']);
?>
  <div class="page-hero"><div class="wrap"><h1>Refund &amp; cancellation policy</h1><p>Last updated: 9 December 2026</p></div></div>
  <article class="doc">
    <div class="note"><b>In short:</b> Pro is a one-time payment of ₹50 for 30 days or ₹399 for a year. Nothing renews automatically, so there is nothing to cancel. If you were charged by mistake or the upgrade didn't work, we'll refund you.</div>

    <h2>1. What you're paying for</h2>
    <p>Pro unlocks Pro features and higher daily AI limits for 30 days (Monthly) or 365 days (Yearly) from the moment your payment succeeds. It is a digital service that starts immediately. The Free plan stays available at no cost.</p>

    <h2>2. Cancellation</h2>
    <p>Pro does not auto-renew and we never charge you again without your action. When your plan ends, your account returns to the Free plan automatically. You keep all your decks, progress and chats.</p>

    <h2>3. When you can get a refund</h2>
    <ul>
      <li><b>Duplicate payment:</b> you were charged more than once for the same upgrade.</li>
      <li><b>Upgrade not applied:</b> your payment succeeded but your account didn't get Pro, and we can't fix it within 48 hours.</li>
      <li><b>Unused purchase:</b> you ask within 7 days of paying and have used fewer than 10 AI requests above the free limits in that time.</li>
    </ul>
    <p>Refunds aren't available for a period you've mostly used, or for accounts suspended for breaking our <a href="/terms">terms</a>.</p>

    <h2>4. How to request a refund</h2>
    <p>Send a message from the <a href="/contact">contact page</a> with the topic "Payments &amp; refunds", using the email address you sign in with. Include your Razorpay payment ID or order ID (from your payment confirmation) and the reason.</p>
    <?php if (SUPPORT_EMAIL !== ''): ?><p>You can also email <?= email_link() ?>.</p><?php endif; ?>

    <h2>5. Processing time</h2>
    <p>We reply within 3 business days. Approved refunds are sent back to the original payment method through Razorpay and usually reach you within 5–7 business days, depending on your bank.</p>

    <h2>6. Failed payments</h2>
    <p>If money left your account but the payment shows as failed, it is normally reversed automatically by your bank or Razorpay within 5–7 business days. If it isn't, contact us with the payment details.</p>
  </article>
<?php page_end();
