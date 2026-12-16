<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'AI tools',
    'desc'  => 'An AI tutor you can ask by typing, by photo or by voice in English, Hinglish or Hindi; flashcards from a topic, your notes or a PDF; print-ready AI question papers with an OMR sheet and answer key; scheduled daily decks; AI quizzes for groups; and a weekly AI study plan, personalised to your exam.',
    'path'  => '/ai-tools',
]);
page_hero('AI tools', 'An AI study partner that\'s <span class="grad">always awake</span>',
    'Personalised to your exam, your weak subjects and the language you think in.');
?>
  <nav class="anchor-nav" aria-label="On this page"><div class="wrap">
    <a href="#tutor">AI tutor</a><a href="#decks">AI deck builder</a><a href="#schedules">Scheduled decks</a>
    <a href="#papers">Question papers</a><a href="#plan">Study plan</a>
    <a href="#quizzes">Group quizzes</a><a href="#personal">Personalisation</a><a href="#limits">Daily limits</a>
  </div></nav>

  <section class="tight">
    <div class="wrap">
      <div class="split reveal" id="tutor">
        <div>
          <span class="kicker">AI tutor</span>
          <h3>Doubts cleared in seconds, in your language</h3>
          <p>Ask like you'd ask a senior. The tutor explains step by step, remembers the conversation, and saves every chat by topic so you can come back to it before the exam.</p>
          <?= ticks(['Answers in English, Hinglish or हिंदी', 'Snap a photo of a question and get a worked solution', 'Ask by voice in Hindi or English (Pro)', '"Explain simpler", "Give an example" and "Quiz me" follow-ups', 'Turn any answer into flashcards with one tap', 'Chats saved by topic: rename or delete them any time']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head"><span class="av" style="background:linear-gradient(135deg,#7c3aed,#2563eb)">AI</span><div>AI Tutor<small>GATE · Computer Science</small></div></div>
            <div class="chat">
              <div class="bubble me">Paging aur segmentation mein difference simple mein samjhao</div>
              <div class="bubble bot"><b>Paging</b> memory ko fixed-size pages mein todta hai, isliye external fragmentation nahi hota.<br><b>Segmentation</b> logical units (code, stack, data) ke size ke hisaab se todta hai, isliye external fragmentation ho sakta hai.</div>
              <div class="bubble me">Ek GATE type question do</div>
            </div>
            <div class="chips"><span>Explain simpler</span><span>Give an example</span><span>Make flashcards</span></div>
          </div>
        </div>
      </div>

      <div class="split rev reveal" id="decks">
        <div>
          <span class="kicker">AI deck builder</span>
          <h3>A full deck from a topic, your notes or a PDF</h3>
          <p>Type a topic like "Mughal administration", paste a page of your notes, or take a photo of your handwritten notes. Choose how many cards and how hard, and the deck is ready in seconds, saved and ready to practise.</p>
          <?= ticks(['Photo of your notes to flashcards; up to 8 pages and PDFs with Pro', '5 to 30 cards per deck', 'Easy, Medium, Hard or Mixed. Hard means real exam-style numericals and traps', 'Choose the language for each deck', 'Every card stays editable']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Build an AI deck</div>
            <div class="form">
              <div><div class="lbl">Topic or notes</div><div class="input">Mughal administration: mansabdari and jagirdari systems</div></div>
              <div><div class="lbl">Cards</div><div class="segs"><span>10</span><span class="on">20</span><span>30</span></div></div>
              <div><div class="lbl">Level</div><div class="segs"><span>Easy</span><span class="on">Medium</span><span>Hard</span><span>Mixed</span></div></div>
            </div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="schedules">
        <div>
          <span class="kicker">Scheduled AI decks</span>
          <h3>A fresh deck every morning, automatically</h3>
          <p>Set a topic once and choose daily or weekly. RevisionDeck generates a new deck at your chosen time and reminds you, so revision happens even on busy days.</p>
          <?= ticks(['Daily or weekly, at the time you pick', 'Uses your notes, level and language', 'Pause or delete a schedule any time']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Schedule</div>
            <div class="form">
              <div><div class="lbl">Topic</div><div class="input">Thermodynamics: first law and heat engines</div></div>
              <div><div class="lbl">Repeat</div><div class="segs"><span>Once</span><span class="on">Daily · 7:00 AM</span><span>Weekly</span></div></div>
            </div>
            <div class="notif"><span class="ic"><?= ic('bell') ?></span><div><b>Your daily deck is ready</b><small>20 hard cards · Thermodynamics</small></div></div>
          </div>
        </div>
      </div>

      <div class="split rev reveal" id="papers">
        <div>
          <span class="kicker">Question papers · Pro</span>
          <h3>Design a real exam paper. Print it. Sit it.</h3>
          <p>Choose your topics, how many questions, the difficulty and the marking scheme. The AI writes the paper and you get a print-ready PDF that looks like the real thing, so you can practise with a pen, a timer and an OMR sheet.</p>
          <?= ticks(['10 to 100 questions, in English, Hindi or Hinglish', 'Sections by topic, marks per question and negative marking (¼, ⅓ or ½)', 'Cover page with instructions, time allowed and Name / Roll no.', 'OMR answer sheet to fill like the real exam', 'Answer key and a short solution for every question', 'Every paper is saved, so you can download it again any time']) ?>
        </div>
        <div class="split-art panel">
          <div class="paper" aria-hidden="true">
            <div class="paper-band"><small>UPSC CSE</small><b>Polity Practice Paper</b><span>PRACTICE<br>PAPER</span></div>
            <div class="paper-info"><div><small>TIME</small>60 min</div><div><small>MAX MARKS</small>100</div><div><small>QUESTIONS</small>50</div><div><small>MARKING</small>+2 / −0.67</div></div>
            <div class="paper-sec">SECTION A <b>Indian Polity</b></div>
            <div class="paper-q"><b>1.</b> Which Article provides for the Finance Commission?
              <div class="opts"><span>(a) Article 270</span><span>(b) Article 280</span><span>(c) Article 312</span><span>(d) Article 324</span></div></div>
            <div class="paper-q"><b>2.</b> The Rajya Sabha can delay a Money Bill for at most:
              <div class="opts"><span>(a) 7 days</span><span>(b) 14 days</span><span>(c) 30 days</span><span>(d) 6 months</span></div></div>
            <div class="paper-omr"><?php for ($i = 1; $i <= 5; $i++): ?><div><b><?= $i ?></b><i></i><i class="<?= $i % 2 ? 'f' : '' ?>"></i><i class="<?= $i % 2 ? '' : 'f' ?>"></i><i></i></div><?php endfor; ?></div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="plan">
        <div>
          <span class="kicker">AI study plan · Pro</span>
          <h3>A 7-day plan built around your weak topics</h3>
          <p>Pick the topics for the week, your daily study time and the days you study. The AI builds a day-by-day plan with learning, revision, practice and PYQ tasks, a daily quiz and a weekly test, and renews it every week from how you actually did.</p>
          <?= ticks(['Tasks sized to your daily hours', 'Tick tasks off and earn XP and streak days', 'Change topics, intensity or task types any time', 'Weak topics from your mocks come first']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head"><span class="av" style="background:linear-gradient(135deg,#a78bfa,#7c3aed)"><?= ic('book') ?></span><div>Study plan<small>Week of 14 Dec · Day 3 of 7</small></div></div>
            <div class="rows">
              <div><span class="ic-sq t-green"><?= ic('check') ?></span><div class="grow"><b>Learn: Fundamental Rights</b><small>45 min · done</small></div></div>
              <div><span class="ic-sq t-blue"><?= ic('cards') ?></span><div class="grow"><b>Revise: Preamble flashcards</b><small>20 min</small></div><span class="tag-btn ghost">Start</span></div>
              <div><span class="ic-sq t-amber"><?= ic('target') ?></span><div class="grow"><b>Practice: 25 PYQs on DPSP</b><small>35 min</small></div><span class="tag-btn ghost">Start</span></div>
              <div><span class="ic-sq t-rose"><?= ic('clock') ?></span><div class="grow"><b>Daily quiz</b><small>10 questions · +20 XP</small></div><span class="tag-btn">Quiz</span></div>
            </div>
          </div>
        </div>
      </div>
      <div class="split rev reveal" id="quizzes">
        <div>
          <span class="kicker">Group quizzes</span>
          <h3>Quiz your whole group in one tap</h3>
          <p>Pick a topic and AI writes multiple-choice questions straight into your group chat. Everyone votes, then sees the right answer with a short explanation.</p>
          <?= ticks(['Questions matched to your group\'s exam', 'Live results as people vote', 'Explanations so everyone learns, not just the winner']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head"><span class="av" style="background:linear-gradient(135deg,#22c55e,#16a34a)">GS</span><div>GATE CSE Squad 2027<small>24 members</small></div></div>
            <div class="poll">
              <div class="meta">Quiz · generated by AI</div>
              <div class="q">Time complexity of building a binary heap from n elements?</div>
              <div class="opt"><i style="width:22%"></i><span>O(n log n)</span><b>22%</b></div>
              <div class="opt right"><i style="width:64%"></i><span>O(n) ✓</span><b>64%</b></div>
              <div class="opt"><i style="width:14%"></i><span>O(log n)</span><b>14%</b></div>
              <div class="meta">Bottom-up heapify does less work at lower levels, so the total is linear.</div>
            </div>
          </div>
        </div>
      </div>

      <div class="split reveal" id="personal">
        <div>
          <span class="kicker">Personalisation</span>
          <h3>Answers that fit you, not everyone</h3>
          <p>Your aspirant profile tells the AI what you're preparing for: your branch, attempt, daily hours, preparation stage, strong and weak subjects, goal and language. It also finds your weak topics from your mock tests and practice, and with Pro builds a 7-day study plan that adapts each week.</p>
          <?= ticks(['More practice on your weak subjects', 'Explanations pitched at your stage', 'Weak-topic report from your mock tests and practice', 'A weekly AI study plan with daily tasks to tick off (Pro)']) ?>
        </div>
        <div class="split-art panel">
          <div class="mock">
            <div class="mock-head">Aspirant profile</div>
            <div class="form">
              <div><div class="lbl">Exam</div><div class="segs"><span class="on">GATE CSE 2027</span></div></div>
              <div><div class="lbl">Weak subjects</div><div class="segs"><span class="on">Algorithms</span><span class="on">TOC</span><span>DBMS</span></div></div>
              <div><div class="lbl">Language</div><div class="segs"><span>English</span><span class="on">Hinglish</span><span>हिंदी</span></div></div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </section>

  <section class="soft" id="limits">
    <div class="wrap">
      <div class="section-head reveal">
        <span class="kicker">Daily limits</span>
        <h2>Generous free AI, more when you need it</h2>
        <p>AI use resets every day (mock tests weekly on Free). The free plan covers most students; Pro is for heavy daily use.</p>
      </div>
      <div class="mini-grid" style="grid-template-columns:repeat(3,1fr)">
        <div class="mini reveal"><div class="ic t-violet"><?= ic('chat') ?></div><h3>AI tutor chats</h3><p><b>10</b> a day free · <b>50</b> with Pro</p></div>
        <div class="mini reveal"><div class="ic t-amber"><?= ic('spark') ?></div><h3>AI decks &amp; quizzes</h3><p><b>5 + 5</b> a day free · <b>30 + 30</b> with Pro</p></div>
        <div class="mini reveal"><div class="ic t-blue"><?= ic('clock') ?></div><h3>Scheduled decks</h3><p><b>3</b> free · <b>10</b> with Pro</p></div>
        <div class="mini reveal"><div class="ic t-cyan"><?= ic('image') ?></div><h3>Photo doubts</h3><p><b>2</b> a day free · <b>15</b> with Pro</p></div>
        <div class="mini reveal"><div class="ic t-green"><?= ic('file') ?></div><h3>Notes → flashcards</h3><p><b>1</b> a day free · <b>10</b> with Pro, plus PDFs</p></div>
        <div class="mini reveal"><div class="ic t-rose"><?= ic('target') ?></div><h3>Mock tests</h3><p><b>1</b> a week free · <b>5</b> a day with Pro</p></div>
        <div class="mini reveal"><div class="ic t-violet"><?= ic('file') ?></div><h3>Question papers</h3><p>Pro · <b>10</b> new papers a day, PDF with OMR &amp; key</p></div>
        <div class="mini reveal"><div class="ic t-blue"><?= ic('book') ?></div><h3>AI study plan</h3><p>Pro · a new 7-day plan every week</p></div>
        <div class="mini reveal"><div class="ic t-amber"><?= ic('news') ?></div><h3>PDF downloads</h3><p>Pro · mock tests, daily quiz and decks</p></div>
      </div>
      <p class="fine">AI can make mistakes. Check important facts against your textbook. <a href="/pricing">Compare plans</a></p>
    </div>
  </section>

<?php cta_band('Ask your first doubt today', 'Free daily AI chats, decks and quizzes. No card needed.'); page_end();
