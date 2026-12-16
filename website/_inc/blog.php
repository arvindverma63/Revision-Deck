<?php
// Blog: posts are PHP files in _inc/posts/<slug>.php that return an array:
//   ['title', 'desc' (meta description, ~150 chars), 'date' => 'YYYY-MM-DD', 'updated'?, 'tags' => [...],
//    'icon' => ic() name, 'tone' => 'blue|amber|green|violet|rose|cyan', 'body' => HTML with <h2> sections]
// The slug is the file name. _inc/ is blocked from the web by .htaccess.
// (Don't write a PHP close tag inside a // comment: PHP ends the comment there.)
require_once __DIR__ . '/layout.php';

const BLOG_PER_PAGE = 9;

const BLOG_TAGS = [
    'study-techniques' => 'Study techniques',
    'exam-strategy'    => 'Exam strategy',
    'planning'         => 'Planning',
    'upsc'             => 'UPSC',
    'ssc'              => 'SSC',
    'jee-neet'         => 'JEE & NEET',
    'gate'             => 'GATE',
    'ai'               => 'Studying with AI',
];

/** All published posts, newest first. Cached per request. */
function blog_posts(): array {
    static $posts = null;
    if ($posts !== null) return $posts;
    $posts = [];
    foreach (glob(__DIR__ . '/posts/*.php') ?: [] as $file) {
        $p = require $file;
        if (!is_array($p) || empty($p['title'])) continue;
        if (($p['date'] ?? '9999') > gmdate('Y-m-d')) continue; // scheduled for later
        $p['slug'] = basename($file, '.php');
        $p['updated'] ??= $p['date'];
        $words = str_word_count(strip_tags($p['body']));
        $p['minutes'] = max(2, (int) round($words / 200));
        $p['words'] = $words;
        $posts[] = $p;
    }
    usort($posts, fn($a, $b) => strcmp($b['date'], $a['date']) ?: strcmp($a['slug'], $b['slug']));
    return $posts;
}

function blog_post(string $slug): ?array {
    foreach (blog_posts() as $p) if ($p['slug'] === $slug) return $p;
    return null;
}

function blog_date(string $ymd): string {
    return date('j M Y', strtotime($ymd));
}

/** Adds id="" to each <h2> and returns [html, [[id, text], ...]] for the table of contents. */
function blog_toc(string $html): array {
    $toc = [];
    $html = preg_replace_callback('#<h2>(.*?)</h2>#s', function ($m) use (&$toc) {
        $text = trim(strip_tags($m[1]));
        $id = trim(preg_replace('/[^a-z0-9]+/', '-', strtolower($text)), '-') ?: 'section';
        $base = $id; $n = 2;
        while (in_array($id, array_column($toc, 0), true)) $id = $base . '-' . $n++;
        $toc[] = [$id, $text];
        return '<h2 id="' . $id . '">' . $m[1] . '</h2>';
    }, $html);
    return [$html, $toc];
}

/** Gradient cover used on cards and the article header (no image files needed). */
function blog_cover(array $p, string $cls = ''): string {
    $tag = BLOG_TAGS[$p['tags'][0] ?? ''] ?? 'RevisionDeck';
    return '<div class="post-cover tone-' . e($p['tone'] ?? 'blue') . ' ' . e($cls) . '" aria-hidden="true">'
        . '<span class="cover-ic">' . ic($p['icon'] ?? 'book') . '</span><span class="cover-tag">' . e($tag) . '</span></div>';
}

function blog_card(array $p, bool $featured = false): string {
    $tags = implode('', array_map(fn($t) => '<span>' . e(BLOG_TAGS[$t] ?? $t) . '</span>', array_slice($p['tags'], 0, 2)));
    return '<a class="post-card' . ($featured ? ' featured' : '') . ' reveal" href="/blog/' . e($p['slug']) . '">'
        . blog_cover($p)
        . '<div class="post-card-body"><div class="post-tags">' . $tags . '</div>'
        . '<h3>' . e($p['title']) . '</h3><p>' . e($p['desc']) . '</p>'
        . '<div class="post-meta"><time datetime="' . e($p['date']) . '">' . blog_date($p['date']) . '</time><span>·</span><span>'
        . $p['minutes'] . ' min read</span></div></div></a>';
}
