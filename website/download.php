<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Download',
    'desc'  => 'Get RevisionDeck for Android: AI flashcards, an AI tutor and study groups for JEE, NEET, GATE, UPSC, SSC and CA aspirants.',
    'path'  => '/download',
]);
page_hero('Download', 'Get RevisionDeck <span class="grad">for Android</span>', 'Free to download. Sign in with Google and start revising in under a minute.');
$ready = DOWNLOAD_URL !== '';
?>
  <div class="wrap">
    <div class="dl-card reveal">
      <img src="/assets/app-icon.png" alt="RevisionDeck app icon" width="120" height="120">
      <div>
        <h2>RevisionDeck</h2>
        <p>AI flashcards, tutor and study groups · Android</p>
        <?php if ($ready): ?>
          <a class="store" href="<?= e(DOWNLOAD_URL) ?>" rel="noopener"><?= play_glyph() ?><span><small>GET IT ON</small><b>Google Play</b></span></a>
        <?php else: ?>
          <span class="store soon"><?= play_glyph() ?><span><small>COMING SOON ON</small><b>Google Play</b></span></span>
          <p style="margin:14px 0 0">We're getting the app ready for Google Play. <a href="/contact?topic=general">Message us</a> if you'd like early access.</p>
        <?php endif; ?>
      </div>
    </div>
  </div>

  <section>
    <div class="wrap">
      <div class="section-head reveal"><span class="kicker">Getting started</span><h2>Three steps to your first deck</h2></div>
      <div class="steps">
        <div class="step reveal"><h3>Install &amp; sign in</h3><p>Install RevisionDeck and tap "Continue with Google". No passwords, no OTP.</p></div>
        <div class="step reveal"><h3>Set up your profile</h3><p>Pick your exam, target year, study hours, weak subjects and language. This is what makes the AI personal.</p></div>
        <div class="step reveal"><h3>Generate &amp; swipe</h3><p>Ask AI for a deck on today's topic and start swiping. Allow notifications to get scheduled-deck reminders.</p></div>
      </div>
    </div>
  </section>

  <section class="soft">
    <div class="wrap">
      <div class="mini-grid">
        <div class="mini reveal"><div class="ic t-blue"><?= ic('phone') ?></div><h3>Android phones</h3><p>Works on modern Android phones. iPhone isn't available yet.</p></div>
        <div class="mini reveal"><div class="ic t-green"><?= ic('shield') ?></div><h3>Google sign-in</h3><p>Use your Google account. We never see your password.</p></div>
        <div class="mini reveal"><div class="ic t-amber"><?= ic('bell') ?></div><h3>Notifications</h3><p>Optional. Used for deck reminders and chat messages.</p></div>
        <div class="mini reveal"><div class="ic t-violet"><?= ic('globe') ?></div><h3>Internet needed</h3><p>AI, groups and sync need a connection.</p></div>
      </div>
    </div>
  </section>

<?php page_end();
