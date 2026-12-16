<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Features',
    'desc'  => 'Swipe flashcards, timed mock tests with score reports, a daily current-affairs quiz, study groups with leaderboards and quiz battles, study partners, Threads, stories and progress tracking. Everything RevisionDeck does.',
    'path'  => '/features',
]);
page_hero('Features', 'Everything you need to <span class="grad">revise, together</span>',
    'Flashcards and practice for the hours you study alone, and groups and partners for the hours you need a push.');
?>
  <nav class="anchor-nav" aria-label="On this page"><div class="wrap">
    <a href="#flashcards">Flashcards</a><a href="#exam-prep">Exam prep</a><a href="#boxes">Subject boxes</a><a href="#groups">Study groups</a>
    <a href="#partners">Study partners</a><a href="#threads">Threads</a><a href="#progress">Progress</a><a href="#more">And more</a>
  </div></nav>

  <section class="tight">
    <div class="wrap">
      <div class="split reveal" id="flashcards">
        <div>
          <span class="kicker">Flashcards &amp; practice</span>
          <h3>Swipe right if you know it. Left if you don't.</h3>
          <p>Practice feels like flicking through cards, not doing homework. Cards you miss come back in a quick review round at the end, so weak spots get extra attention.</p>
          <?= ticks(['Create decks by hand or with AI, and edit any card later', 'Review round for the cards you got wrong', 'Undo a swipe if your thumb slipped', 'Public decks you can share and private ones just for you']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Thermodynamics · 8 / 20</div>
            <div class="mock-card">
              <span class="tag" style="font-size:11px;font-weight:700;color:var(--brand);background:#e8f1fe;padding:4px 10px;border-radius:999px">JEE · Physics</span>
              <div class="q">In an adiabatic process, which quantity stays constant?</div>
              <div class="a"><b style="color:var(--ok)">Heat exchanged is zero</b> (Q = 0), so ΔU = −W.</div>
            </div>
            <div class="mock-actions"><span class="round no"><?= ic('x') ?></span><span class="round yes"><?= ic('check') ?></span></div>
          </div>
        </div>
      </div>

      <div class="split rev reveal" id="exam-prep">
        <div>
          <span class="kicker">Exam prep</span>
          <h3>Timed mock tests that tell you what to fix</h3>
          <p>Sit a real-feel test on any topic or the full syllabus, with a timer, negative marking and a question palette. The report shows your score, accuracy and time, then lists the topics to revise first.</p>
          <?= ticks(['10 to 100 questions, with optional −¼, −⅓ or −½ negative marking', 'Mark for review, jump between questions, auto-submit when time is up', 'Per-topic accuracy and time per question in the report (Pro)', 'Download the test as a PDF: your answers with solutions, or a blank paper with an OMR sheet (Pro)', 'Weak-topic report and a weekly AI study plan that adapts to your progress (Pro)', 'Daily current-affairs quiz for UPSC and SSC, built from the day\'s national news']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Mock test report</div>
            <div class="kv"><div><b>38/50</b><span>score</span></div><div><b>81%</b><span>accuracy</span></div><div><b>41m</b><span>time</span></div></div>
            <div class="poll">
              <div class="meta">Accuracy by topic</div>
              <div class="opt right"><i style="width:92%"></i><span>Indian Polity</span><b>92%</b></div>
              <div class="opt"><i style="width:74%"></i><span>Modern History</span><b>74%</b></div>
              <div class="opt"><i style="width:48%"></i><span>Economy</span><b>48%</b></div>
              <div class="meta">Revise first: Economy · Geography</div>
            </div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="boxes">
        <div>
          <span class="kicker">Subject boxes</span>
          <h3>Keep every subject in its own box</h3>
          <p>Group related decks into boxes like "Physics" or "Indian Polity" so your library stays tidy as it grows. Share a whole box with friends using a link.</p>
          <?= ticks(['Organise decks by subject, chapter or week', 'Share a box with one link', 'Open shared boxes from friends in one tap']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">My boxes</div>
            <div class="rows">
              <div><span class="ic-sq t-blue"><?= ic('box') ?></span><div class="grow"><b>Physics</b><small>6 decks · 142 cards</small></div><span class="tag-btn ghost">Share</span></div>
              <div><span class="ic-sq t-green"><?= ic('box') ?></span><div class="grow"><b>Organic Chemistry</b><small>4 decks · 96 cards</small></div><span class="tag-btn ghost">Share</span></div>
              <div><span class="ic-sq t-violet"><?= ic('box') ?></span><div class="grow"><b>Maths: Calculus</b><small>3 decks · 75 cards</small></div><span class="tag-btn ghost">Share</span></div>
            </div>
          </div>
        </div>
      </div>

      <div class="split rev reveal" id="groups">
        <div>
          <span class="kicker">Study groups</span>
          <h3>Your batch, in one chat</h3>
          <p>Create a group for coaching friends or classmates and invite them with a link. Discuss doubts, share photos of notes and run polls, or let AI write quiz questions on today's topic.</p>
          <?= ticks(['Group chat with photos, videos, files and invite links', 'Live &ldquo;typing&hellip;&rdquo; and who&rsquo;s online, edit and delete messages, search the chat', 'Polls and AI-generated quiz questions with explanations', 'Weekly leaderboard for quiz answers, check-ins and cards learnt', 'Quiz battles: 5 or 10 AI questions for the whole group (Pro)', 'Group streaks to keep everyone showing up']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head"><span class="av" style="background:linear-gradient(135deg,#22c55e,#16a34a)">GS</span><div>GATE CSE Squad 2027<small>24 members</small></div></div>
            <div class="chat">
              <div class="bubble bot"><b>Riya</b><br>Anyone done the DBMS normalisation PYQs?</div>
              <div class="bubble me">Yes! Posting an AI quiz on it now</div>
            </div>
            <div class="poll">
              <div class="meta">Quiz · generated by AI</div>
              <div class="q">A relation in BCNF is always in…</div>
              <div class="opt right"><i style="width:71%"></i><span>3NF ✓</span><b>71%</b></div>
              <div class="opt"><i style="width:29%"></i><span>4NF</span><b>29%</b></div>
            </div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="partners">
        <div>
          <span class="kicker">Study partners</span>
          <h3>Find someone preparing for the same exam</h3>
          <p>Browse aspirants with the same exam and target year, send a request, and start a private chat once they accept. Studying is easier when someone else is counting on you.</p>
          <?= ticks(['Suggestions based on your exam', 'Private chats with live typing and last seen; edit or delete your messages, mute notifications', '24-hour stories to share your daily progress', 'Hide your profile from search any time in Settings']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Suggested partners</div>
            <div class="rows">
              <div><span class="av" style="background:linear-gradient(135deg,#f59e0b,#ef4444)">AK</span><div class="grow"><b>Aman K.</b><small>GATE CSE 2027 · Pune</small></div><span class="tag-btn">Connect</span></div>
              <div><span class="av" style="background:linear-gradient(135deg,#06b6d4,#3b82f6)">SP</span><div class="grow"><b>Sneha P.</b><small>GATE CSE 2027 · Delhi</small></div><span class="tag-btn">Connect</span></div>
              <div><span class="av" style="background:linear-gradient(135deg,#8b5cf6,#ec4899)">RV</span><div class="grow"><b>Rahul V.</b><small>GATE CSE 2026 · Jaipur</small></div><span class="tag-btn ghost">Requested</span></div>
            </div>
          </div>
        </div>
      </div>

      <div class="split rev reveal" id="threads">
        <div>
          <span class="kicker">Threads</span>
          <h3>A feed made only for aspirants</h3>
          <p>Post a doubt, a strategy or a photo of your notes, and filter the feed by topic and exam. Like, comment and learn from people a few months ahead of you.</p>
          <?= ticks(['Posts by topic and exam, with photos', 'Likes, comments and replies', 'Report anything that breaks the rules', 'Boost your post to the top for 24 hours (Pro)']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Threads · UPSC</div>
            <div class="rows">
              <div><span class="av" style="background:linear-gradient(135deg,#f59e0b,#ef4444)">NK</span><div class="grow"><b>Neha K.</b><small>How I revise Polity in 20 minutes a day</small></div><span class="tag-btn ghost">♥ 86</span></div>
              <div><span class="av" style="background:linear-gradient(135deg,#06b6d4,#3b82f6)">AS</span><div class="grow"><b>Arjun S.</b><small>Best source for Economy current affairs?</small></div><span class="tag-btn ghost">24 replies</span></div>
            </div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="progress">
        <div>
          <span class="kicker">Progress</span>
          <h3>See your effort add up</h3>
          <p>Every practice session is saved with your score and time. Watch your streak, your accuracy and a 7-day activity chart, and open any deck's history to see how you've improved.</p>
          <?= ticks(['Practice history for every deck', 'Daily streak and accuracy', '7-day activity chart', 'XP, levels and achievement badges for quizzes, tasks and streaks']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">This week</div>
            <div class="bars"><?php foreach ([45, 70, 38, 88, 60, 100, 76] as $h): ?><i style="height:<?= $h ?>%"></i><?php endforeach; ?></div>
            <div class="bars-x"><span>M</span><span>T</span><span>W</span><span>T</span><span>F</span><span>S</span><span>S</span></div>
            <div class="kv"><div><b>12</b><span>day streak</span></div><div><b>92%</b><span>accuracy</span></div><div><b>418</b><span>cards</span></div></div>
          </div>
        </div>
      </div>
    </div>
  </section>

  <section class="soft" id="more">
    <div class="wrap">
      <div class="section-head reveal"><span class="kicker">And more</span><h2>Small things that make a big difference</h2></div>
      <div class="mini-grid">
        <?php foreach ([
            ['globe', 't-blue', 'Three languages', 'English, Hinglish or Hindi for AI answers and decks.'],
            ['moon', 't-violet', 'Dark mode', 'Easy on the eyes for late-night revision.'],
            ['bell', 't-amber', 'Reminders', 'Get nudged when your scheduled deck is ready.'],
            ['shield', 't-green', 'Google sign-in', 'One tap to sign in. No passwords to remember.'],
            ['image', 't-cyan', 'Photo sharing', 'Snap your notes and share them in groups.'],
            ['link', 't-rose', 'Invite links', 'Bring friends into a group with one link.'],
            ['pencil', 't-blue', 'Edit anything', 'Fix or delete any card, deck or message.'],
            ['file', 't-amber', 'Export to PDF', 'Print any deck or keep it offline as a PDF (Pro).'],
            ['trophy', 't-violet', 'Pro badge', 'Pro members get a badge and come first in partner suggestions.'],
            ['target', 't-green', 'Personal profile', 'Your exam, hours and weak subjects shape the AI.'],
        ] as [$i, $t, $h, $p]): ?>
          <div class="mini reveal"><div class="ic <?= $t ?>"><?= ic($i) ?></div><h3><?= $h ?></h3><p><?= $p ?></p></div>
        <?php endforeach; ?>
      </div>
    </div>
  </section>

<?php cta_band('Try every feature free', 'Decks, practice, groups and partners cost nothing. Go Pro for full mock tests, a study plan and more daily AI.'); page_end();
