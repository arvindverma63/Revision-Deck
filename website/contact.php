<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Contact us',
    'desc'  => 'Contact the RevisionDeck team for help with your account, payments and refunds, reporting content, or feedback. We usually reply within 1–2 business days.',
    'path'  => '/contact',
    'crumbs' => [['Contact us', '/contact']],
    'schema' => ['@type' => 'ContactPage', 'name' => 'Contact RevisionDeck', 'url' => canonical('/contact')],
]);
page_hero('Support', 'How can we <span class="grad">help?</span>',
    'Questions about your account, a payment or a feature? Send us a message and a real person will reply, usually within 1–2 business days.');
?>
  <section class="tight">
    <div class="wrap contact-layout">
      <aside class="contact-side">
        <div class="contact-card-x">
          <span class="ic t-blue"><?= ic('clock') ?></span>
          <div><h3>Fast, human replies</h3><p>We read every message and usually reply within 1–2 business days (Mon–Sat).</p></div>
        </div>
        <div class="contact-card-x">
          <span class="ic t-amber"><?= ic('shield') ?></span>
          <div><h3>Payments &amp; refunds</h3><p>Include your Razorpay payment ID and the date. See our <a href="/refund">refund policy</a>.</p></div>
        </div>
        <div class="contact-card-x">
          <span class="ic t-rose"><?= ic('x') ?></span>
          <div><h3>Report content</h3><p>Spam, abuse or copyright problems in a group, chat, story or public deck.</p></div>
        </div>
        <div class="contact-card-x">
          <span class="ic t-green"><?= ic('spark') ?></span>
          <div><h3>Feedback &amp; ideas</h3><p>Tell us what would make your revision easier. Many features started as a message.</p></div>
        </div>
        <?php if (SUPPORT_EMAIL !== ''): ?>
        <div class="contact-card-x"><span class="ic t-violet"><?= ic('chat') ?></span><div><h3>Prefer email?</h3><p><?= email_link() ?></p></div></div>
        <?php endif; ?>
        <p class="contact-faq">Quick answers: <a href="/faq">read the FAQ</a> · <a href="/pricing">plans &amp; pricing</a></p>
      </aside>

      <div>
        <form class="cform" data-contact-form novalidate>
          <div class="cform-head">
            <h2>Send us a message</h2>
            <p>Fields marked <span class="req">*</span> are required.</p>
          </div>
          <div class="cform-row">
            <label><span>Your name <span class="req">*</span></span><input name="name" required maxlength="100" autocomplete="name" placeholder="e.g. Priya Sharma"></label>
            <label><span>Email <span class="req">*</span></span><input name="email" type="email" required maxlength="190" autocomplete="email" placeholder="The one you use in the app"></label>
          </div>
          <div class="cform-row">
            <label><span>Phone <span class="opt">(optional)</span></span><input name="phone" type="tel" maxlength="30" autocomplete="tel" inputmode="tel" placeholder="+91 98765 43210"></label>
            <label>Topic
              <select name="topic">
                <option value="general">General question</option>
                <option value="account">Account &amp; sign-in</option>
                <option value="payment">Payments &amp; refunds</option>
                <option value="report">Report content</option>
                <option value="feedback">Feedback &amp; ideas</option>
              </select>
            </label>
          </div>
          <label><span>Message <span class="req">*</span></span>
            <textarea name="message" rows="7" required minlength="10" maxlength="4000" placeholder="How can we help? For payments, include your Razorpay payment ID. For bugs, tell us your phone model and what you were doing."></textarea>
            <span class="cform-count" data-count>0 / 4000</span>
          </label>
          <label class="hp" aria-hidden="true">Website<input name="website" tabindex="-1" autocomplete="off"></label>
          <div class="cform-foot">
            <button class="btn btn-primary" type="submit"><?= ic('arrow') ?> Send message</button>
            <p class="cform-status" role="status" aria-live="polite"></p>
          </div>
          <p class="cform-privacy">We use your details only to reply to you. See our <a href="/privacy">privacy policy</a>.</p>
        </form>
        <div class="cform-done" data-contact-done hidden>
          <div class="done-ic"><?= ic('check') ?></div>
          <h2>Message sent</h2>
          <p data-done-text>Thanks! Your message has reached our team. We usually reply within 1–2 business days.</p>
          <button class="btn btn-ghost" type="button" data-contact-again>Send another message</button>
        </div>
      </div>
    </div>
  </section>
<?php page_end();
