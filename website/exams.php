<?php
require __DIR__ . '/_inc/layout.php';
page_start([
    'title' => 'Exams',
    'desc'  => 'How RevisionDeck helps you prepare for JEE, NEET, GATE, UPSC, SSC, CA and other competitive exams with AI flashcards, quizzes and a personal tutor.',
    'path'  => '/exams',
]);
page_hero('Exams', 'Built around <span class="grad">your exam</span>',
    'Choose your exam when you sign up. AI cards, quizzes and tutor answers follow its syllabus and question style.');

$exams = [
    ['jee', 'JEE', '#2563eb', 'JEE Main &amp; Advanced', 'Formula recall, concept traps and quick numericals for Physics, Chemistry and Maths. Use Hard decks for multi-concept problems.',
        'Rotational dynamics formulas · Named organic reactions · Limits and continuity tricks'],
    ['neet', 'NEET', '#16a34a', 'NEET UG', 'NCERT-line facts for Biology, plus Physics and Chemistry concepts. Short daily decks keep huge syllabi fresh.',
        'Human physiology · Plant kingdom classification · Chemical bonding'],
    ['gate', 'GATE', '#7c3aed', 'GATE', 'Branch-specific technical subjects and engineering aptitude. Quiz your group on previous-year-style questions.',
        'OS deadlocks · DBMS normalisation · Digital logic · Engineering maths'],
    ['upsc', 'UPSC', '#d97706', 'UPSC Civil Services', 'Polity articles, history timelines, geography and current-affairs facts. Revise in English or Hindi.',
        'Constitutional articles · Mughal administration · Monsoon mechanism · Economic survey terms'],
    ['ssc', 'SSC', '#0284c7', 'SSC CGL, CHSL &amp; more', 'Static GK, reasoning shortcuts, vocabulary and quantitative aptitude formulas in quick, swipeable decks.',
        'One-word substitutions · Percentage shortcuts · Important days and awards'],
    ['ca', 'CA', '#e11d48', 'CA Foundation, Inter &amp; Final', 'Accounting standards, law sections and tax provisions. Turn your own notes into cards and revise them daily.',
        'Accounting standards · Companies Act sections · GST basics'],
];
?>
  <section class="tight">
    <div class="wrap">
      <div class="exam-grid">
        <?php foreach ($exams as [$id, $short, $color, $name, $desc, $eg]): ?>
          <article class="exam reveal" id="<?= $id ?>">
            <span class="badge-x" style="background:<?= $color ?>"><?= $short ?></span>
            <h3><?= $name ?></h3>
            <p><?= $desc ?></p>
            <div class="eg"><b>Example deck topics</b><?= $eg ?></div>
          </article>
        <?php endforeach; ?>
        <article class="exam reveal" id="other" style="grid-column:1/-1">
          <span class="badge-x" style="background:var(--navy)">Other</span>
          <h3>Preparing for something else?</h3>
          <p>Choose "Other" and type your field: state PSCs, banking, CUET, CAT, university exams or anything you're studying. The AI tunes cards and answers to what you enter.</p>
        </article>
      </div>
    </div>
  </section>

  <section class="soft">
    <div class="wrap">
      <div class="section-head reveal"><span class="kicker">For every exam</span><h2>The same tools, tuned to you</h2></div>
      <div class="mini-grid">
        <div class="mini reveal"><div class="ic t-amber"><?= ic('spark') ?></div><h3>Exam-style AI cards</h3><p>Questions written in the style your exam actually asks.</p></div>
        <div class="mini reveal"><div class="ic t-violet"><?= ic('chat') ?></div><h3>Tutor in your language</h3><p>English, Hinglish or Hindi, whichever you think in.</p></div>
        <div class="mini reveal"><div class="ic t-green"><?= ic('users') ?></div><h3>Same-exam groups</h3><p>Groups and partners preparing for the same exam.</p></div>
        <div class="mini reveal"><div class="ic t-blue"><?= ic('clock') ?></div><h3>Daily revision</h3><p>Scheduled decks so you revise even on busy days.</p></div>
      </div>
    </div>
  </section>

<?php cta_band('Start preparing smarter today', 'Pick your exam, generate your first deck and start swiping.'); page_end();
