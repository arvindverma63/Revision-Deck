<?php
// GET /api/quiz/daily — today's quiz for the student's exam (10 MCQs), built once per day (IST) and shared by
// everyone preparing for that exam. Free sees the first 3 questions; Pro sees all.
//  - Exams with a current-affairs section (UPSC, PSC, SSC, banking, railway, police, defence…): questions from the
//    last two days' national news, UPSC style or SSC one-liner style. ?exam=upsc|ssc picks the style for them.
//  - Every other exam (GATE, JEE, NEET, CA…): exam-level questions from its own syllabus, different topics each day.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mcq.php';
require_once __DIR__ . '/../../utils/exam_profile.php';

const DAILY_QUIZ_SIZE = 10;
const DAILY_QUIZ_FREE = 3;
const NEWS_FEEDS = [ // national policy, economy, international, science (each capped so no feed dominates)
    'https://economictimes.indiatimes.com/news/economy/policy/rssfeeds/1106944246.cms',
    'https://www.livemint.com/rss/economy',
    'https://www.thehindu.com/news/international/feeder/default.rss',
    'https://www.thehindu.com/sci-tech/science/feeder/default.rss',
    'https://www.thehindu.com/news/national/feeder/default.rss',
];
const NEWS_PER_FEED = 12;

@set_time_limit(120);
$uid = authenticate();
$db  = getDB();
$today   = gmdate('Y-m-d', time() + 19800); // India date (UTC+5:30)
$aspirant  = loadAspirant($db, $uid);
$studentEx = studentExam($aspirant);
$asked     = strtolower((string) ($_GET['exam'] ?? ''));
// Current affairs only for exams that test it (or when no exam is chosen); the style follows the exam unless asked.
$isNews  = $studentEx === '' || examHasCurrentAffairs($studentEx);
$examKey = in_array($asked, ['upsc', 'ssc'], true) && $isNews ? $asked
         : ($studentEx !== '' ? examCurrentAffairsStyle($studentEx) : 'upsc');

if (!$isNews) {
    // ---- Daily exam quiz from the syllabus ----
    $cacheKey = 'x' . substr(md5(examSlug($studentEx)), 0, 14) . '-v1'; // exam_key is VARCHAR(20)
    $subjects = examSubjects($db, $studentEx);
    $st = $db->prepare('SELECT questions, source, created_at FROM daily_quizzes WHERE quiz_date = ? AND exam_key = ?');
    $st->execute([$today, $cacheKey]);
    $row = $st->fetch();
    if (!$row) {
        // Rotate through the syllabus: each day takes the next few topics, spread over different subjects.
        $pool = [];
        foreach ($subjects as $s) {
            foreach ($s['topics'] ?: [$s['name']] as $t) $pool[] = $s['topics'] ? "{$s['name']}: $t" : $t;
        }
        $dayNo = intdiv(strtotime($today), 86400);
        $picked = [];
        if ($pool) {
            $step = max(1, intdiv(count($pool), 5));
            for ($i = 0; $i < min(5, count($pool)); $i++) $picked[] = $pool[($dayNo * 5 + $i * $step) % count($pool)];
            $picked = array_values(array_unique($picked));
        }
        try {
            $questions = generateMcqs(['exam' => $studentEx, 'language' => 'english'], $studentEx, // shared by all students of the exam
                $picked ? 'Mixed syllabus' : "Full $studentEx syllabus", '', DAILY_QUIZ_SIZE, $picked,
                "This is the daily practice quiz for $studentEx aspirants. Match the real $studentEx paper: same difficulty, "
                . 'question style and mix of conceptual and numerical questions (with exact numeric options where it applies). '
                . 'Stay strictly inside this exam\'s syllabus. ' . examSyllabusLine($subjects)
                . ' Set the topic field to the subject name.');
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        $db->prepare('INSERT IGNORE INTO daily_quizzes (quiz_date, exam_key, questions, source, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())')
           ->execute([$today, $cacheKey, json_encode($questions, JSON_UNESCAPED_UNICODE), 'syllabus']);
        $st->execute([$today, $cacheKey]);
        $row = $st->fetch();
    }
    $pro = isUserPro($db, $uid);
    $all = json_decode($row['questions'], true) ?: [];
    $visible = $pro ? $all : array_slice($all, 0, DAILY_QUIZ_FREE);
    $topics = array_values(array_unique(array_filter(array_map(fn($q) => (string) ($q['topic'] ?? ''), $all))));
    sendSuccess([
        'date'         => $today,
        'exam'         => examSlug($studentEx, 40),
        'exam_name'    => $studentEx,
        'kind'         => 'exam',
        'source'       => 'syllabus',
        'topics'       => array_slice($topics, 0, 6),
        'negative'     => examNegative($studentEx),
        'total'        => count($all),
        'questions'    => $visible,
        'locked_count' => count($all) - count($visible),
        'is_pro'       => $pro,
    ]);
}

/** Recent headlines + summaries from the feeds (last ~2 days), newest first. */
$GLOBALS['feedCounts'] = [];
function fetchNewsItems(): array {
    $mh = curl_multi_init();
    $hs = [];
    foreach (NEWS_FEEDS as $url) {
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true, CURLOPT_FOLLOWLOCATION => true, CURLOPT_TIMEOUT => 12,
            CURLOPT_USERAGENT => 'Mozilla/5.0 (compatible; RevisionDeckQuiz/1.0)',
        ]);
        curl_multi_add_handle($mh, $ch);
        $hs[] = $ch;
    }
    do { curl_multi_exec($mh, $running); if ($running) curl_multi_select($mh, 1.0); } while ($running);
    $items = [];
    foreach ($hs as $ch) {
        $xml = @simplexml_load_string((string) curl_multi_getcontent($ch), 'SimpleXMLElement', LIBXML_NOCDATA);
        curl_multi_remove_handle($mh, $ch);
        curl_close($ch);
        if (!$xml || !isset($xml->channel->item)) continue;
        $taken = 0;
        foreach ($xml->channel->item as $it) {
            if ($taken >= NEWS_PER_FEED) break;
            $ts = strtotime((string) $it->pubDate) ?: time();
            if ($ts < time() - 3 * 86400) continue;
            $title = trim(html_entity_decode(strip_tags((string) $it->title)));
            $desc  = trim(html_entity_decode(strip_tags((string) $it->description)));
            if ($title === '') continue;
            $taken++;
            $GLOBALS['feedCounts'][parse_url(curl_getinfo($ch, CURLINFO_EFFECTIVE_URL), PHP_URL_HOST) ?: '?'] = $taken;
            $items[] = ['ts' => $ts, 'text' => $title . ($desc !== '' ? ' — ' . mb_substr($desc, 0, 220) : '')];
        }
    }
    curl_multi_close($mh);
    usort($items, fn($a, $b) => $b['ts'] <=> $a['ts']);
    return array_slice(array_map(fn($i) => $i['text'], $items), 0, 60);
}

$st = $db->prepare('SELECT questions, source, created_at FROM daily_quizzes WHERE quiz_date = ? AND exam_key = ?');
$cacheKey = "$examKey-v4"; // bump to rebuild today's cached quiz after prompt changes
$st->execute([$today, $cacheKey]);
$row = $st->fetch();

if (!$row) {
    $news = fetchNewsItems();
    $examName = $examKey === 'ssc' ? 'SSC CGL/CHSL' : 'UPSC Civil Services Prelims';
    $style = $examKey === 'ssc'
        ? 'SSC style: short factual one-liners (who, where, which scheme, which ministry, awards, sports, appointments).'
        : 'UPSC style: test understanding of the issue, related constitutional bodies, schemes, places, science or economy concepts behind the news.';
    $profile = ['exam' => $examName, 'language' => 'english'];
    $source = 'news';
    try {
        if (count($news) >= 8) {
            // Step 1: keep only items an exam setter would actually ask about.
            try {
                $numbered = implode("\n", array_map(fn($t, $i) => "$i. $t", $news, array_keys($news)));
                $pick = json_decode(groqChat([['role' => 'user', 'content' =>
                    "You set current-affairs questions for $examName. From these news items pick the 14 most exam-relevant: "
                    . 'national government schemes, policies and laws, constitutional bodies, RBI and the economy (GDP, inflation, indices), '
                    . 'international relations and summits, defence, science and space, environment and climate, national awards and sports. '
                    . 'Reject state-level politics, local events, crime, accidents, party politics and opinion. '
                    . "Return JSON only: {\"keep\":[item numbers]}\n\n$numbered"]], 400, true, 'low'), true);
                $keep = array_values(array_filter(array_map('intval', (array) ($pick['keep'] ?? [])), fn($i) => isset($news[$i])));
                if (count($keep) >= 8) $news = array_map(fn($i) => $news[$i], array_unique($keep));
            } catch (Throwable $e) {
                // use all items
            }            $notes = "Today's news items (use ONLY facts stated here, do not invent dates or numbers):\n- " . implode("\n- ", $news);
            $questions = generateMcqs($profile, $examName, 'Current affairs', $notes, DAILY_QUIZ_SIZE, [],
                "These are daily current-affairs questions. $style Each question must be answerable from one news item. "
                . 'Only use items of national or international importance (government schemes and policies, appointments, reports and indices, '
                . 'summits and bilateral relations, defence, science and space, economy and RBI, environment, national-level sports and awards). '
                . 'Skip local events, crime, accidents, celebrity news and school or college functions. '
                . 'Use the topic field for the area: Polity, Economy, International, Science & Tech, Environment, Sports, Awards, Schemes, States.');
        } else {
            // Feeds unreachable: fall back to static GK so the quiz still works, and say so.
            $source = 'gk';
            $questions = generateMcqs($profile, $examName, 'Static general knowledge and general studies', '', DAILY_QUIZ_SIZE, [], $style);
        }
    } catch (RuntimeException $e) {
        sendError($e->getMessage(), 422);
    }
    $db->prepare('INSERT IGNORE INTO daily_quizzes (quiz_date, exam_key, questions, source, created_at) VALUES (?, ?, ?, ?, UTC_TIMESTAMP())')
       ->execute([$today, $cacheKey, json_encode($questions, JSON_UNESCAPED_UNICODE), $source]);
    $st->execute([$today, $cacheKey]);
    $row = $st->fetch();
}

$pro = isUserPro($db, $uid);
$all = json_decode($row['questions'], true) ?: [];
$visible = $pro ? $all : array_slice($all, 0, DAILY_QUIZ_FREE);

sendSuccess([
    'date'         => $today,
    'exam'         => $examKey,
    'exam_name'    => $studentEx !== '' ? $studentEx : ($examKey === 'ssc' ? 'SSC' : 'UPSC'),
    'kind'         => 'current_affairs',
    'negative'     => $studentEx !== '' ? examNegative($studentEx) : ($examKey === 'upsc' ? 1 / 3 : 0.25),
    'source'       => $row['source'],
    'total'        => count($all),
    'questions'    => $visible,
    'locked_count' => count($all) - count($visible),
    'is_pro'       => $pro,
] + ($uid === TEST_UID ? ['debug_feeds' => $GLOBALS['feedCounts']] : []));
