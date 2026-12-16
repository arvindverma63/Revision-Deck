<?php
// Shared header, footer and helpers for every website page.
// A page requires this file, calls page_start([title, desc, path]), prints its HTML, then calls page_end().
// (Don't write a PHP close tag inside a // comment: PHP ends the comment there.)
require_once __DIR__ . '/config.php';

function e($s): string { return htmlspecialchars((string) $s, ENT_QUOTES, 'UTF-8'); }

function asset(string $path): string {
    $file = __DIR__ . '/../assets/' . $path;
    return '/assets/' . $path . (is_file($file) ? '?v=' . filemtime($file) : '');
}

/** Absolute URL on the canonical domain (what search engines index). */
function canonical(string $path = '/'): string { return CANONICAL_URL . $path; }

/** Prints JSON-LD structured data. */
function json_ld(array $data): string {
    return '<script type="application/ld+json">' . json_encode(['@context' => 'https://schema.org'] + $data, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE) . '</script>';
}

function email_link(): string {
    return SUPPORT_EMAIL === '' ? '' : '<a href="mailto:' . e(SUPPORT_EMAIL) . '">' . e(SUPPORT_EMAIL) . '</a>';
}

const ICONS = [
    'check'   => '<path d="M20 6 9 17l-5-5"/>',
    'x'       => '<path d="M18 6 6 18M6 6l12 12"/>',
    'arrow'   => '<path d="M5 12h14M13 6l6 6-6 6"/>',
    'cards'   => '<rect x="3" y="6" width="14" height="15" rx="2"/><path d="M7 3h12a2 2 0 0 1 2 2v12"/>',
    'spark'   => '<path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M5.6 18.4l2.1-2.1M16.3 7.7l2.1-2.1"/><circle cx="12" cy="12" r="3"/>',
    'chat'    => '<path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/><path d="M8 9h8M8 13h5"/>',
    'users'   => '<path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/>',
    'partner' => '<circle cx="9" cy="8" r="4"/><path d="M3 21a6 6 0 0 1 12 0"/><path d="M16 11l2 2 4-4"/>',
    'chart'   => '<path d="M3 3v18h18"/><path d="m7 15 4-4 3 3 6-6"/>',
    'bell'    => '<path d="M18 8a6 6 0 0 0-12 0c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.7 21a2 2 0 0 1-3.4 0"/>',
    'globe'   => '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a14 14 0 0 1 0 18M12 3a14 14 0 0 0 0 18"/>',
    'box'     => '<path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="m3 8 9 5 9-5M12 13v8"/>',
    'clock'   => '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    'mic'     => '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
    'trophy'  => '<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8 21h8M9 17h6"/>',
    'file'    => '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5M9 13h6M9 17h4"/>',
    'news'    => '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M7 8h10M7 12h4M7 16h4M14 12h3v4h-3z"/>',
    'shield'  => '<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/>',
    'moon'    => '<path d="M21 13A9 9 0 1 1 11 3a7 7 0 0 0 10 10z"/>',
    'image'   => '<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="9" cy="9" r="2"/><path d="m21 15-5-5L5 21"/>',
    'link'    => '<path d="M10 13a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-1 1"/><path d="M14 11a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l1-1"/>',
    'target'  => '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1"/>',
    'flame'   => '<path d="M12 2c1 3.5 4 5 4 9a4 4 0 0 1-8 0c0-1.6.7-2.7 1.5-3.6C10 9.5 12 8 12 2z"/><path d="M7 16.5A6 6 0 0 0 17 16c1.3 1.1 2 2.4 2 3.5 0 2-3.1 3.5-7 3.5s-7-1.5-7-3.5c0-1.1.7-2.2 2-3z"/>',
    'book'    => '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20V3H6.5A2.5 2.5 0 0 0 4 5.5z"/><path d="M4 19.5A2.5 2.5 0 0 0 6.5 22H20v-5"/>',
    'pencil'  => '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z"/>',
    'phone'   => '<rect x="6" y="2" width="12" height="20" rx="2"/><path d="M11 18h2"/>',
];

function ic(string $name, string $cls = ''): string {
    return '<svg class="' . e($cls) . '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'
        . (ICONS[$name] ?? '') . '</svg>';
}

function play_glyph(): string {
    return '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M3.6 2.3 13.4 12l-9.8 9.7c-.4-.2-.6-.6-.6-1.1V3.4c0-.5.2-.9.6-1.1zm11 8.5 2.6-2.6 3.2 1.8c.9.5.9 1.6 0 2.1l-3.2 1.8-2.6-2.6zm-1.2 1.2 2.6 2.6-11.3 6.5zm0-2.4L4.1 3.1l11.3 6.5z"/></svg>';
}

function ticks(array $items): string {
    return '<ul class="ticks">' . implode('', array_map(fn($t) => '<li>' . ic('check') . '<span>' . $t . '</span></li>', $items)) . '</ul>';
}

const NAV = [
    '/features' => 'Features',
    '/ai-tools' => 'AI tools',
    '/exams'    => 'Exams',
    '/pricing'  => 'Pricing',
    '/blog'     => 'Blog',
    '/faq'      => 'FAQ',
];

function page_start(array $p): void {
    $title  = $p['title'];
    $desc   = $p['desc'];
    $path   = $p['path'] ?? '/';
    $full   = $path === '/' ? $title : $title . ' · RevisionDeck';
    $canon  = canonical($path);
    $image  = $p['image'] ?? canonical('/assets/og-image.png');
    $type   = $p['type'] ?? 'website';
    $nav    = '';
    $section = '/' . explode('/', trim($path, '/'))[0];
    foreach (NAV as $href => $label) {
        $nav .= '<a href="' . $href . '"' . ($href === $section ? ' class="active" aria-current="page"' : '') . '>' . $label . '</a>';
    }
    // Structured data: the site and organisation on the home page, breadcrumbs and page schemas elsewhere.
    $ld = '';
    if ($path === '/') {
        $ld .= json_ld(['@type' => 'Organization', 'name' => 'RevisionDeck', 'url' => canonical('/'),
            'logo' => canonical('/assets/app-icon.png'), 'description' => $desc]);
        $ld .= json_ld(['@type' => 'WebSite', 'name' => 'RevisionDeck', 'url' => canonical('/'), 'inLanguage' => 'en-IN']);
    }
    if (empty($p['crumbs']) && $path !== '/' && empty($p['noindex'])) $p['crumbs'] = [[$title, $path]];
    if (!empty($p['crumbs'])) {
        $items = [['@type' => 'ListItem', 'position' => 1, 'name' => 'Home', 'item' => canonical('/')]];
        foreach ($p['crumbs'] as $i => [$name, $href]) {
            $items[] = ['@type' => 'ListItem', 'position' => $i + 2, 'name' => $name, 'item' => canonical($href)];
        }
        $ld .= json_ld(['@type' => 'BreadcrumbList', 'itemListElement' => $items]);
    }
    foreach (isset($p['schema']['@type']) ? [$p['schema']] : ($p['schema'] ?? []) as $schema) $ld .= json_ld($schema);
    ?><!DOCTYPE html>
<html lang="en-IN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title><?= e($full) ?></title>
<meta name="description" content="<?= e($desc) ?>">
<link rel="canonical" href="<?= e($canon) ?>">
<link rel="alternate" hreflang="en-IN" href="<?= e($canon) ?>">
<link rel="alternate" type="application/rss+xml" title="RevisionDeck Blog" href="<?= canonical('/blog/feed.xml') ?>">
<meta name="robots" content="<?= !empty($p['noindex']) ? 'noindex, follow' : 'index, follow, max-image-preview:large, max-snippet:-1' ?>">
<meta name="theme-color" content="#0b2a5b">
<link rel="icon" href="/assets/logo.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/assets/apple-touch-icon.png">
<meta property="og:type" content="<?= e($type) ?>">
<meta property="og:site_name" content="RevisionDeck">
<meta property="og:locale" content="en_IN">
<meta property="og:title" content="<?= e($full) ?>">
<meta property="og:description" content="<?= e($desc) ?>">
<meta property="og:url" content="<?= e($canon) ?>">
<meta property="og:image" content="<?= e($image) ?>">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="RevisionDeck: AI flashcards, tutor and study groups for exam aspirants">
<?php if (!empty($p['published'])): ?>
<meta property="article:published_time" content="<?= e($p['published']) ?>">
<meta property="article:modified_time" content="<?= e($p['modified'] ?? $p['published']) ?>">
<?php endif; ?>
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="<?= e($full) ?>">
<meta name="twitter:description" content="<?= e($desc) ?>">
<meta name="twitter:image" content="<?= e($image) ?>">
<link rel="stylesheet" href="<?= asset('site.css') ?>">
<?= $ld ?>
<?= $p['head'] ?? '' ?>
</head><body>
<a class="skip" href="#main">Skip to content</a>
<div class="announce"><div class="wrap"><span class="tag">NEW</span><span>AI question papers with an OMR sheet and answer key, plus a weekly AI study plan.</span><a href="/ai-tools#papers">See what's new <?= ic('arrow') ?></a></div></div>
<header class="header">
  <div class="wrap">
    <a class="logo" href="/" aria-label="RevisionDeck home"><img src="/assets/logo.svg" alt="" width="34" height="34"><span>Revision<b>Deck</b></span></a>
    <nav class="nav" aria-label="Main"><?= $nav ?></nav>
    <div class="spacer"></div>
    <a class="btn btn-ghost btn-sm" href="/contact">Contact</a>
    <a class="btn btn-primary btn-sm" href="/download">Get the app</a>
    <button class="menu-toggle" aria-label="Open menu" aria-expanded="false" aria-controls="mobile-nav">
      <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M4 7h16M4 12h16M4 17h16"/></svg>
    </button>
  </div>
  <nav class="mobile-nav" id="mobile-nav" aria-label="Mobile">
    <a href="/">Home</a><?= $nav ?><a href="/contact">Contact</a>
    <a class="btn btn-primary" href="/download">Get the app</a>
  </nav>
</header>
<main id="main">
<?php
}

function page_hero(string $kicker, string $title, string $lead = '', string $extra = ''): void { ?>
  <section class="page-hero center">
    <div class="wrap">
      <?php if ($kicker): ?><span class="kicker"><?= $kicker ?></span><?php endif; ?>
      <h1><?= $title ?></h1>
      <?php if ($lead): ?><p><?= $lead ?></p><?php endif; ?>
      <?= $extra ?>
    </div>
  </section>
<?php }

function cta_band(string $title = 'Your next revision session starts here',
                  string $text = 'Free to start. Make your first AI deck in under a minute.'): void { ?>
  <section class="cta">
    <div class="wrap">
      <div class="cta-box reveal">
        <div><h2><?= $title ?></h2><p><?= $text ?></p></div>
        <div class="ctas">
          <a class="btn btn-light" href="/download"><?= play_glyph() ?> Get the app</a>
          <a class="btn btn-outline-light" href="/pricing">See pricing</a>
        </div>
      </div>
    </div>
  </section>
<?php }

function page_end(): void { ?>
</main>
<footer class="footer">
  <div class="wrap">
    <div class="cols">
      <div>
        <a class="logo" href="/"><img src="/assets/logo.svg" alt="" width="34" height="34"><span>Revision<b>Deck</b></span></a>
        <p>AI flashcards, a personal tutor and study groups for India's exam aspirants.</p>
      </div>
      <div><h4>Product</h4><ul><li><a href="/features">Features</a></li><li><a href="/ai-tools">AI tools</a></li><li><a href="/exams">Exams</a></li><li><a href="/pricing">Pricing</a></li><li><a href="/download">Download</a></li></ul></div>
      <div><h4>Learn</h4><ul><li><a href="/blog">Blog</a></li><li><a href="/blog/feed.xml">RSS feed</a></li><li><a href="/faq">FAQ</a></li></ul></div>
      <div><h4>Help</h4><ul><li><a href="/contact">Contact us</a></li><?php if (SUPPORT_EMAIL !== ''): ?><li><?= email_link() ?></li><?php endif; ?></ul></div>
      <div><h4>Legal</h4><ul><li><a href="/privacy">Privacy policy</a></li><li><a href="/terms">Terms of service</a></li><li><a href="/refund">Refund &amp; cancellation</a></li></ul></div>
    </div>
    <div class="bottom"><span>© <?= date('Y') ?> RevisionDeck. All rights reserved.</span><span>Made in India for aspirants everywhere.</span></div>
  </div>
</footer>
<script src="<?= asset('site.js') ?>" defer></script>
</body>
</html>
<?php }
