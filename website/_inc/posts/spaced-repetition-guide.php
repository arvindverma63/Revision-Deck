<?php
return [
    'title' => 'Spaced repetition: how to remember what you study for months, not days',
    'desc'  => 'A practical guide to spaced repetition for JEE, NEET, UPSC and SSC aspirants: why we forget, the review schedule that works, and how to fit it into a busy day.',
    'date'  => '2026-12-15',
    'tags'  => ['study-techniques', 'planning'],
    'icon'  => 'clock',
    'tone'  => 'blue',
    'body'  => <<<'HTML'
<p>You spend a whole Sunday on the Mughal administration, or on rotational motion. You understand it. A month later, in a mock test, it is gone. This is not a problem with your memory. It is how memory works for everyone, and it has a well-tested fix: <strong>spaced repetition</strong>.</p>

<h2>Why you forget what you studied</h2>
<p>In the 1880s the psychologist Hermann Ebbinghaus measured how quickly he forgot lists he had learned. The result, the <em>forgetting curve</em>, is steep: a large part of new material fades within a day or two unless you revisit it. Rereading the same chapter again and again does little to change that curve.</p>
<p>What does change it is <strong>reviewing at the right moment</strong>: just as a memory starts to fade. Each successful recall makes the memory more stable, so the next review can wait longer. A fact you review on day 1, day 3, day 7 and day 21 can stay with you for months, with only a few minutes of work each time.</p>

<h2>A simple schedule you can start today</h2>
<p>You don't need software to begin. After you study a topic, review it on this schedule:</p>
<table>
  <thead><tr><th>Review</th><th>When</th><th>Time needed</th></tr></thead>
  <tbody>
    <tr><td>1st</td><td>Next day</td><td>10–15 min</td></tr>
    <tr><td>2nd</td><td>3 days later</td><td>5–10 min</td></tr>
    <tr><td>3rd</td><td>1 week later</td><td>5 min</td></tr>
    <tr><td>4th</td><td>3 weeks later</td><td>5 min</td></tr>
    <tr><td>5th</td><td>2 months later</td><td>2–5 min</td></tr>
  </tbody>
</table>
<p>If you get a review badly wrong, move that topic back to the start. If it was easy, you can stretch the next gap. This adjusting is the heart of every good spaced-repetition system.</p>

<h2>Review by recalling, not by rereading</h2>
<p>Spacing works best when each review is a <strong>test</strong>. Close the book and try to answer: <em>What are the three conditions for total internal reflection? Which article covers the Finance Commission?</em> Struggling a little to recall is what strengthens the memory. Rereading feels productive but mostly builds familiarity, not recall.</p>
<blockquote class="tip"><b>Tip:</b> Turn every topic into 10–20 short questions the first time you study it. Those questions become your reviews for the next two months.</blockquote>

<h2>How to fit it into a busy day</h2>
<ul>
  <li><strong>Do reviews first.</strong> Spend the first 20–30 minutes of each study session on due reviews, then move to new material. Reviews pile up quickly if you skip them.</li>
  <li><strong>Keep cards small.</strong> One fact or idea per question. Big questions are slow to review and hard to mark right or wrong.</li>
  <li><strong>Use dead time.</strong> A 10-minute bus ride is enough to clear a day's reviews on your phone.</li>
  <li><strong>Cap new material.</strong> Adding 200 new cards a day feels great for a week and then buries you in reviews. 20–40 a day is sustainable for most people.</li>
</ul>

<h2>Where it helps most (and least)</h2>
<p>Spaced repetition is ideal for things you must <em>retrieve</em> quickly: formulas, reactions, constitutional articles, dates, definitions, vocabulary, standard results. It is less useful on its own for skills like solving a new numerical or writing an answer. For those, combine it with practice: use cards for the building blocks and timed questions for the skill.</p>

<h2>Doing it in RevisionDeck</h2>
<p>RevisionDeck schedules this for you. Every card you rate (Again, Hard, Good, Easy) gets its next review date automatically, and the Today screen shows exactly what is due. You can build cards yourself, or paste your notes and let AI write the questions, then edit anything that needs fixing.</p>
HTML,
    'faq' => [
        ['How many cards should I review per day?', 'Whatever is due, plus 20–40 new cards for most students. If reviews take more than about 45 minutes a day, add fewer new cards for a week.'],
        ['What if I miss a few days?', 'Do not try to clear everything at once. Review the oldest due cards first for 30 minutes a day until you catch up, and add no new cards until then.'],
        ['Is spaced repetition useful for maths and physics?', 'Yes, for formulas, standard results and the first step of common problem types. Pair it with regular timed problem practice for the solving skill itself.'],
    ],
];
