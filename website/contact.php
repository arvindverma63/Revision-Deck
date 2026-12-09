<?php
require __DIR__ . '/_inc/layout.php';
page_start(['title' => 'Contact us', 'desc' => 'Get help with RevisionDeck: account, payments, refunds and feedback.', 'path' => '/contact']);
?>
  <div class="page-hero"><div class="wrap"><h1>Contact us</h1><p>We usually reply within 1–2 business days.</p></div></div>
  <article class="doc">
    <form class="cform" data-contact-form novalidate>
      <h2>Send us a message</h2>
      <div class="cform-row">
        <label>Your name<input name="name" required maxlength="100" autocomplete="name"></label>
        <label>Email<input name="email" type="email" required maxlength="190" autocomplete="email" placeholder="The one you use in the app"></label>
      </div>
      <label>Topic
        <select name="topic">
          <option value="general">General question</option>
          <option value="account">Account &amp; sign-in</option>
          <option value="payment">Payments &amp; refunds</option>
          <option value="report">Report content</option>
          <option value="feedback">Feedback &amp; ideas</option>
        </select>
      </label>
      <label>Message<textarea name="message" rows="6" required minlength="10" maxlength="4000" placeholder="How can we help? For payments, include your Razorpay payment ID."></textarea></label>
      <label class="hp" aria-hidden="true">Website<input name="website" tabindex="-1" autocomplete="off"></label>
      <div class="cform-foot">
        <button class="btn btn-primary" type="submit">Send message</button>
        <p class="cform-status" role="status" aria-live="polite"></p>
      </div>
    </form>

    <?php if (SUPPORT_EMAIL !== ''): ?><div class="note"><b>Prefer email?</b> <?= email_link() ?></div><?php endif; ?>

    <div class="contact-grid">
      <div class="contact-card"><h3>Account &amp; sign-in</h3><p>Trouble signing in with Google, changing your profile, or deleting your account.</p></div>
      <div class="contact-card"><h3>Payments &amp; refunds</h3><p>Upgrade not showing, duplicate charge or refund request. Include your Razorpay payment ID. See the <a href="/refund">refund policy</a>.</p></div>
      <div class="contact-card"><h3>Report content</h3><p>Spam, abuse or copyright problems in a study group, chat, story or public deck.</p></div>
      <div class="contact-card"><h3>Feedback &amp; ideas</h3><p>Tell us what would make your revision easier. We read every message.</p></div>
    </div>

    <h2>Before you write</h2>
    <ul>
      <li>Send your email from the Google account you use in the app, so we can find your account quickly.</li>
      <li>For payment issues, include the payment ID or order ID and the date.</li>
      <li>For bugs, tell us your phone model and what you were doing when it happened.</li>
    </ul>
  </article>
<?php page_end();
