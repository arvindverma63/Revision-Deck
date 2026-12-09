<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Pricing',
    'desc'  => 'RevisionDeck is free to use. Monthly Standard is ₹199 for 30 days of higher daily AI limits, paid once with UPI, cards or net banking. No auto-renewal.',
    'path'  => '/pricing',
]);
page_hero('Pricing', 'Simple pricing. <span class="grad">Start free.</span>',
    'Flashcards, practice, groups and partners are free forever. Upgrade only when you want more AI every day.');
$y = ic('check', 'yes'); $n = ic('x', 'no');
?>
  <section class="tight">
    <div class="wrap">
      <div class="plans">
        <div class="plan reveal">
          <h3>Free</h3>
          <p class="desc">Everything you need to start revising.</p>
          <div class="price"><b>₹0</b><span>forever</span></div>
          <ul>
            <li><?= ic('check') ?>Flashcard decks and swipe practice</li>
            <li><?= ic('check') ?>Study groups, partners and chat</li>
            <li><?= ic('check') ?><span><strong>10</strong> AI tutor chats a day</span></li>
            <li><?= ic('check') ?><span><strong>5</strong> AI decks and <strong>5</strong> AI quizzes a day</span></li>
            <li><?= ic('check') ?><span>Up to <strong>3</strong> scheduled decks</span></li>
          </ul>
          <a class="btn btn-ghost" href="/download">Get started</a>
        </div>
        <div class="plan pop reveal">
          <span class="badge">Most popular</span>
          <h3>Monthly Standard</h3>
          <p class="desc">For serious aspirants who use AI every day.</p>
          <div class="price"><b>₹199</b><span>/ 30 days</span></div>
          <ul>
            <li><?= ic('check') ?>Everything in Free</li>
            <li><?= ic('check') ?><span><strong>50</strong> AI tutor chats a day</span></li>
            <li><?= ic('check') ?><span><strong>30</strong> AI decks and <strong>30</strong> AI quizzes a day</span></li>
            <li><?= ic('check') ?><span>Up to <strong>10</strong> scheduled decks</span></li>
            <li><?= ic('check') ?>Pay once, no auto-renewal</li>
          </ul>
          <a class="btn btn-primary" href="/download">Upgrade in the app</a>
        </div>
      </div>

      <div class="compare-wrap reveal">
        <table class="compare">
          <thead><tr><th>Compare plans</th><th>Free</th><th class="pro">Monthly Standard</th></tr></thead>
          <tbody>
            <tr><td class="group" colspan="3">Study</td></tr>
            <tr><td>Flashcard decks &amp; cards</td><td>Unlimited</td><td>Unlimited</td></tr>
            <tr><td>Swipe practice &amp; review rounds</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Practice history, streaks &amp; stats</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Subject boxes &amp; sharing</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td class="group" colspan="3">AI (resets daily)</td></tr>
            <tr><td>AI tutor chats</td><td>10 / day</td><td><b>50 / day</b></td></tr>
            <tr><td>AI-generated decks</td><td>5 / day</td><td><b>30 / day</b></td></tr>
            <tr><td>AI quizzes for groups</td><td>5 / day</td><td><b>30 / day</b></td></tr>
            <tr><td>Scheduled daily/weekly decks</td><td>3</td><td><b>10</b></td></tr>
            <tr><td class="group" colspan="3">Community</td></tr>
            <tr><td>Study groups, polls &amp; photos</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Study partners &amp; private chat</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Stories</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td class="group" colspan="3">Billing</td></tr>
            <tr><td>Price</td><td>₹0</td><td>₹199 per 30 days</td></tr>
            <tr><td>Auto-renewal</td><td>—</td><td><?= $n ?> Never</td></tr>
          </tbody>
        </table>
      </div>
      <p class="fine">Prices include applicable taxes. Payments are processed securely by Razorpay (UPI, cards, net banking).</p>
    </div>
  </section>

  <section class="soft">
    <div class="wrap">
      <div class="section-head reveal"><span class="kicker">Billing questions</span><h2>Good to know</h2></div>
      <div class="faq reveal">
        <details><summary>How do I upgrade?</summary><p>In the app, open Settings → "Daily AI limits &amp; Plan" (or tap "Upgrade" when you reach a limit) and choose Monthly Standard. You pay through Razorpay and the higher limits apply as soon as the payment succeeds.</p></details>
        <details><summary>Will I be charged again automatically?</summary><p>No. Monthly Standard is a one-time payment for 30 days. When it ends you return to the free plan, and you keep all your decks, progress and chats.</p></details>
        <details><summary>What happens when I hit a daily limit?</summary><p>AI features pause until the next day. Everything else, like practice, decks, groups and chat, keeps working without limits.</p></details>
        <details><summary>Can I get a refund?</summary><p>Yes, in some cases, such as a duplicate charge or an upgrade that didn't apply. See the <a href="/refund">refund &amp; cancellation policy</a>.</p></details>
      </div>
    </div>
  </section>

<?php cta_band('Start free, upgrade any time', 'No card needed to start. Pay only if you want more AI each day.'); page_end();
