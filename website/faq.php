<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'FAQ',
    'desc'  => 'Answers to common questions about RevisionDeck: getting started, AI features, study groups and partners, plans and payments, and your account and privacy.',
    'path'  => '/faq',
]);
page_hero('FAQ', 'Questions, <span class="grad">answered</span>',
    'Can\'t find what you need? <a href="/contact">Send us a message</a> and we\'ll help.');

$groups = [
    'start' => ['Getting started', [
        ['What is RevisionDeck?', 'A study app for competitive exam aspirants. It combines flashcards and swipe practice, an AI tutor, AI-generated decks and quizzes, study groups and study partners in one place.'],
        ['Which exams does it support?', 'JEE, NEET, GATE, UPSC, SSC and CA have built-in support. For anything else, choose "Other" and type your field, and the AI tunes cards and answers to it. See <a href="/exams">Exams</a>.'],
        ['How do I sign up?', 'Install the app and tap "Continue with Google". Then tell us your exam, target year and study hours. That\'s it.'],
        ['Is it available on iPhone?', 'Not yet. RevisionDeck is available for Android phones right now.'],
        ['Is RevisionDeck free?', 'Yes. Decks, practice, groups and partners are free, and the free plan includes a daily allowance of AI. See <a href="/pricing">Pricing</a>.'],
    ]],
    'ai' => ['AI features', [
        ['Can I study in Hindi or Hinglish?', 'Yes. Pick English, Hinglish or Hindi in your profile, and the AI tutor and AI decks use that language. You can also choose a language per deck.'],
        ['How accurate are AI-generated cards?', 'They\'re written to match your exam and level and are usually very good, but AI can make mistakes. Every card can be edited or deleted, so check anything that looks off.'],
        ['Can AI make cards from my own notes?', 'Yes. Paste your notes into the AI deck builder and it turns them into cards. You choose the number of cards (5 to 30) and the difficulty.'],
        ['What are scheduled decks?', 'Set a topic once and choose daily or weekly. RevisionDeck creates a fresh deck at your chosen time and sends a reminder.'],
        ['Why did AI stop working for today?', 'You\'ve reached your daily AI limit. It resets the next day. Pro raises the limits. Everything else keeps working.'],
    ]],
    'social' => ['Groups &amp; partners', [
        ['How do I join a study group?', 'Ask a member for the group\'s invite link, or create your own group and share its link with friends.'],
        ['How does partner matching work?', 'RevisionDeck suggests aspirants preparing for the same exam. Send a request, and once they accept you can chat privately.'],
        ['Can I hide my profile?', 'Yes. Turn off your public profile in Settings → Privacy and you won\'t appear in partner suggestions.'],
        ['Can I edit or delete messages?', 'Yes, in private chats you can edit or delete your own messages, and you can mute notifications for any chat.'],
    ]],
    'billing' => ['Plans &amp; payments', [
        ['How much is Pro?', '₹50 for 30 days or ₹399 for a year (about ₹33 a month), including applicable taxes. You pay once through Razorpay with UPI, cards or net banking. Nothing renews automatically.'],
        ['What do I get with Pro?', 'Timed mock tests of up to 100 questions with a per-topic report, a weak-topic report, a weekly AI study plan, notes and PDFs to flashcards, voice doubts in Hindi or English, the full daily current-affairs quiz, higher AI limits, groups of up to 50 members with quiz battles, post boosts, deck PDF export and a Pro badge. The basics stay free.'],
        ['Does it renew automatically?', 'No. It\'s a one-time payment. When the 30 days end you return to the free plan unless you choose to buy again.'],
        ['Can I get a refund?', 'In some cases, such as a duplicate charge or an upgrade that didn\'t apply. See the <a href="/refund">refund policy</a>.'],
    ]],
    'account' => ['Account &amp; privacy', [
        ['What data do you collect?', 'Your Google name and email, the profile details you add, the content you create and basic usage. We don\'t sell your data or show third-party ads. See the <a href="/privacy">privacy policy</a>.'],
        ['How do I delete my account?', 'Send a request from the <a href="/contact?topic=account">contact page</a> using the email you sign in with, and we\'ll delete your account and its data within 30 days.'],
        ['I can\'t sign in. What should I do?', 'Make sure you\'re using the same Google account as before and that your phone has a working connection. If it still fails, <a href="/contact?topic=account">contact us</a> with your phone model.'],
    ]],
];
?>
  <nav class="anchor-nav" aria-label="On this page"><div class="wrap">
    <?php foreach ($groups as $id => [$label]): ?><a href="#<?= $id ?>"><?= $label ?></a><?php endforeach; ?>
  </div></nav>

  <section class="tight">
    <div class="wrap">
      <div class="faq-groups">
        <?php foreach ($groups as $id => [$label, $qs]): ?>
          <div class="reveal">
            <h2 id="<?= $id ?>"><?= $label ?></h2>
            <div class="faq">
              <?php foreach ($qs as [$q, $a]): ?><details><summary><?= $q ?></summary><p><?= $a ?></p></details><?php endforeach; ?>
            </div>
          </div>
        <?php endforeach; ?>
      </div>
    </div>
  </section>

<?= json_ld(['@type' => 'FAQPage', 'mainEntity' => array_merge(...array_map(fn($g) => array_map(fn($qa) => [
    '@type' => 'Question', 'name' => strip_tags($qa[0]),
    'acceptedAnswer' => ['@type' => 'Answer', 'text' => strip_tags(html_entity_decode($qa[1], ENT_QUOTES))]], $g[1]), array_values($groups)))]) ?>
<?php cta_band('Still have a question?', 'We usually reply within 1–2 business days.');
page_end();
