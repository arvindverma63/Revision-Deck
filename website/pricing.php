<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Pricing',
    'desc'  => 'RevisionDeck is free to use. Pro is ₹50 for 30 days or ₹399 for a year: mock tests with reports, an AI study plan, notes-to-flashcards, voice doubts and more. Paid once, no auto-renewal.',
    'path'  => '/pricing',
]);
page_hero('Pricing', 'Simple pricing. <span class="grad">Start free.</span>',
    'Flashcards, practice, groups and partners are free forever. Go Pro when you want full mock tests, a study plan and more AI every day.');
$y = ic('check', 'yes'); $n = ic('x', 'no');
?>
  <section class="tight">
    <div class="wrap">
      <div class="plans three">
        <div class="plan reveal">
          <h3>Free</h3>
          <p class="desc">Everything you need to start revising.</p>
          <div class="price"><b>₹0</b><span>forever</span></div>
          <ul>
            <li><?= ic('check') ?>Flashcard decks and swipe practice</li>
            <li><?= ic('check') ?>Study groups, partners and chat</li>
            <li><?= ic('check') ?><span><strong>10</strong> AI tutor chats a day</span></li>
            <li><?= ic('check') ?><span><strong>5</strong> AI decks and <strong>5</strong> AI quizzes a day</span></li>
            <li><?= ic('check') ?><span><strong>1</strong> short mock test a week</span></li>
            <li><?= ic('check') ?><span>Daily current-affairs quiz (3 questions)</span></li>
          </ul>
          <a class="btn btn-ghost" href="/download">Get started</a>
        </div>
        <div class="plan reveal">
          <h3>Pro · Monthly</h3>
          <p class="desc">Try every Pro feature for a month.</p>
          <div class="price"><b>₹50</b><span>/ 30 days</span></div>
          <ul>
            <li><?= ic('check') ?>Everything in Free</li>
            <li><?= ic('check') ?><span>Mock tests of <strong>30–100</strong> questions with a full report</span></li>
            <li><?= ic('check') ?>Weak-topic report and a weekly AI study plan</li>
              <li><?= ic('check') ?>AI question papers as PDF, with OMR sheet &amp; answer key</li>
            <li><?= ic('check') ?>Notes &amp; PDFs to flashcards, voice doubts</li>
            <li><?= ic('check') ?><span><strong>50</strong> AI chats, <strong>30</strong> AI decks and quizzes a day</span></li>
            <li><?= ic('check') ?>Pay once, no auto-renewal</li>
          </ul>
          <a class="btn btn-ghost" href="/download">Upgrade in the app</a>
        </div>
        <div class="plan pop reveal">
          <span class="badge">Best value · save 33%</span>
          <h3>Pro · Yearly</h3>
          <p class="desc">Just ₹33 a month for a full year of prep.</p>
          <div class="price"><b>₹399</b><span>/ year</span></div>
          <ul>
            <li><?= ic('check') ?>Everything in Pro Monthly</li>
            <li><?= ic('check') ?>365 days from the day you pay</li>
            <li><?= ic('check') ?>Pro badge, priority partner matching</li>
            <li><?= ic('check') ?>Groups up to 50 members, quiz battles</li>
            <li><?= ic('check') ?>Boost posts, export decks to PDF</li>
            <li><?= ic('check') ?>Pay once, no auto-renewal</li>
          </ul>
          <a class="btn btn-primary" href="/download">Upgrade in the app</a>
        </div>
      </div>

      <div class="compare-wrap reveal">
        <table class="compare">
          <thead><tr><th>Compare plans</th><th>Free</th><th class="pro">Pro</th></tr></thead>
          <tbody>
            <tr><td class="group" colspan="3">Study</td></tr>
            <tr><td>Flashcard decks &amp; cards</td><td>Unlimited</td><td>Unlimited</td></tr>
            <tr><td>Swipe practice &amp; review rounds</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Practice history, streaks &amp; stats</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Subject boxes &amp; sharing</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Export decks to PDF</td><td><?= $n ?></td><td><?= $y ?></td></tr>
            <tr><td class="group" colspan="3">Exam prep</td></tr>
            <tr><td>Timed mock tests</td><td>1 a week, up to 10 questions</td><td><b>5 a day, up to 100 questions</b></td></tr>
            <tr><td>Mock test report</td><td>Score &amp; answers</td><td><b>Per-topic accuracy, time, what to revise</b></td></tr>
            <tr><td>Weak-topic report</td><td>Your weakest topic</td><td><b>Every topic</b></td></tr>
            <tr><td>Weekly AI study plan</td><td><?= $n ?></td><td><?= $y ?></td></tr>
          <tr><td>AI question papers (PDF with OMR sheet &amp; answer key)</td><td><?= $n ?></td><td><b>10 / day</b></td></tr>
          <tr><td>Download mock tests &amp; daily quiz as PDF</td><td><?= $n ?></td><td><?= $y ?></td></tr>
            <tr><td>Daily current-affairs quiz (UPSC/SSC)</td><td>3 questions</td><td><b>All 10 + explanations</b></td></tr>
            <tr><td class="group" colspan="3">AI (resets daily)</td></tr>
            <tr><td>AI tutor chats</td><td>10 / day</td><td><b>50 / day</b></td></tr>
            <tr><td>Photo doubts</td><td>2 / day</td><td><b>15 / day</b></td></tr>
            <tr><td>Voice doubts (Hindi/English)</td><td><?= $n ?></td><td><?= $y ?></td></tr>
            <tr><td>Notes photo → flashcards</td><td>1 / day, 1 page</td><td><b>10 / day, 8 pages + PDFs</b></td></tr>
            <tr><td>AI-generated decks</td><td>5 / day</td><td><b>30 / day</b></td></tr>
            <tr><td>AI quizzes for groups</td><td>5 / day</td><td><b>30 / day</b></td></tr>
            <tr><td>Scheduled daily/weekly decks</td><td>3</td><td><b>10</b></td></tr>
            <tr><td class="group" colspan="3">Community</td></tr>
            <tr><td>Study groups, polls &amp; photos</td><td>Up to 15 members</td><td><b>Up to 50 members</b></td></tr>
            <tr><td>Group leaderboard</td><td><?= $y ?></td><td><?= $y ?></td></tr>
            <tr><td>Start quiz battles in groups</td><td><?= $n ?></td><td><?= $y ?></td></tr>
            <tr><td>Study partners &amp; private chat</td><td><?= $y ?></td><td><b>Priority in matching</b></td></tr>
            <tr><td>Boost a post to the top for 24 hours</td><td><?= $n ?></td><td><b>3 a month</b></td></tr>
            <tr><td>Pro badge</td><td><?= $n ?></td><td><?= $y ?></td></tr>
            <tr><td class="group" colspan="3">Billing</td></tr>
            <tr><td>Price</td><td>₹0</td><td>₹50 per 30 days or ₹399 per year</td></tr>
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
        <details><summary>How do I upgrade?</summary><p>In the app, open Settings → "Daily AI limits &amp; Plan", or tap any Pro feature, then choose Yearly or Monthly. You pay through Razorpay and Pro starts as soon as the payment succeeds.</p></details>
        <details><summary>Will I be charged again automatically?</summary><p>No. Both plans are one-time payments, for 30 days or 365 days. When your plan ends you return to Free, and you keep all your decks, tests, progress and chats.</p></details>
        <details><summary>Can I switch from Monthly to Yearly?</summary><p>Yes. Buy Yearly at any time and the 365 days are added to the time you have left.</p></details>
        <details><summary>What happens when I hit a daily limit?</summary><p>AI features pause until the next day. Everything else, like practice, decks, groups and chat, keeps working without limits.</p></details>
        <details><summary>Can I get a refund?</summary><p>Yes, in some cases, such as a duplicate charge or an upgrade that didn't apply. See the <a href="/refund">refund &amp; cancellation policy</a>.</p></details>
      </div>
    </div>
  </section>

<?php cta_band('Start free, upgrade any time', 'No card needed to start. Go Pro only when you want more.'); page_end();
