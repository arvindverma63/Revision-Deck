<?php
return [
    'title' => 'How to analyse a mock test: the three-pass method',
    'desc'  => 'Taking mock tests is only half the work. A step-by-step method to analyse every mock for JEE, NEET, GATE, SSC or UPSC Prelims and turn mistakes into marks.',
    'date'  => '2026-12-06',
    'tags'  => ['exam-strategy', 'jee-neet', 'ssc', 'gate'],
    'icon'  => 'chart',
    'tone'  => 'amber',
    'body'  => <<<'HTML'
<p>Many aspirants take dozens of mock tests and see their scores barely move. The reason is almost always the same: they check the score, glance at the answer key and move on. The real value of a mock is in the hour <em>after</em> it. Here is a method that makes that hour count.</p>

<h2>Before you start: take the mock properly</h2>
<ul>
  <li>Use the real time limit and sit in one go, without your phone.</li>
  <li>Mark questions as you go: <strong>✓</strong> sure, <strong>?</strong> guessed, <strong>✗</strong> skipped.</li>
  <li>Note the time when you finish each section, so you can see where the minutes went.</li>
</ul>

<h2>Pass 1: sort every question into a bucket</h2>
<p>Go through the whole paper and put each question into one of these buckets:</p>
<table>
  <thead><tr><th>Bucket</th><th>What it means</th><th>Fix</th></tr></thead>
  <tbody>
    <tr><td>Didn't know</td><td>The concept or fact was new to you</td><td>Study it, then make cards</td></tr>
    <tr><td>Forgot</td><td>You had studied it, but couldn't recall it</td><td>Add it to spaced review</td></tr>
    <tr><td>Silly mistake</td><td>Calculation slip, misread question, wrong option marked</td><td>Change a habit (see below)</td></tr>
    <tr><td>Time</td><td>Could solve it, but ran out of time or skipped it</td><td>Work on selection and speed</td></tr>
    <tr><td>Lucky guess</td><td>Right answer, but you marked it "?"</td><td>Treat it as wrong and study it</td></tr>
  </tbody>
</table>
<p>The lucky-guess bucket matters. A correct guess hides a gap that will cost you marks on exam day.</p>

<h2>Pass 2: find the pattern</h2>
<p>Now count. Ten questions in "Forgot" is a revision problem, not a learning problem: you need more frequent review, not more new chapters. Lots of "Silly mistakes" means a process problem. Many "Time" questions means you are spending too long on hard questions early on.</p>
<p>Look at the subject and chapter of each wrong answer too. Three wrong answers from the same chapter in one mock is a clear signal of where to spend the next week.</p>

<h2>Pass 3: write fixes you can act on</h2>
<p>For each pattern, write one concrete action:</p>
<ul>
  <li><strong>Didn't know / Forgot:</strong> make flashcards for every such question <em>today</em>, while the context is fresh.</li>
  <li><strong>Silly mistakes:</strong> pick one rule, e.g. "underline NOT and EXCEPT in every question" or "write units on every step".</li>
  <li><strong>Time:</strong> practise a first round where you only attempt questions you can solve in under a minute, then come back.</li>
  <li><strong>Negative marking:</strong> track how often your "?" answers are right. If it is well below half, guess less.</li>
</ul>

<h2>Keep a mistake log</h2>
<p>A simple table with date, question, bucket and fix becomes your most valuable revision material in the final month. Before each new mock, spend ten minutes reading the last log. You will be surprised how often the same mistake comes back.</p>

<h2>How often should you take mocks?</h2>
<p>Early in your preparation, one full mock every week or two is plenty, with topic tests in between. In the last two to three months, increase to two or three a week, but never take a new mock before you have analysed the last one.</p>
<blockquote class="tip"><b>In RevisionDeck:</b> mock tests and the daily quiz show your score, time taken and every explanation, and you can download a paper as a PDF to practise offline. Pro users can also design full question papers with an answer key and OMR sheet.</blockquote>
HTML,
    'faq' => [
        ['How long should mock analysis take?', 'Roughly as long as the mock itself. For a three-hour paper, spend one to three hours on analysis, ideally the same day.'],
        ['Should I retake the same mock?', 'Not straight away. Re-attempt only the questions you got wrong or guessed after two weeks, to check the fix has stuck.'],
    ],
];
