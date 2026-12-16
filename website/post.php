<?php
// One blog article: /blog/<slug> (rewritten to post.php?slug=<slug> by .htaccess).
require __DIR__ . '/_inc/blog.php';

$slug = (string) ($_GET['slug'] ?? '');
$post = preg_match('/^[a-z0-9-]+$/', $slug) ? blog_post($slug) : null;
if (!$post) {
    http_response_code(404);
    require __DIR__ . '/404.php';
    exit;
}

[$body, $toc] = blog_toc($post['body']);
$url = canonical('/blog/' . $post['slug']);
$all = blog_posts();
// Related: most shared tags first, then newest.
$related = array_filter($all, fn($p) => $p['slug'] !== $post['slug']);
usort($related, fn($a, $b) => count(array_intersect($b['tags'], $post['tags'])) <=> count(array_intersect($a['tags'], $post['tags']))
    ?: strcmp($b['date'], $a['date']));
$related = array_slice($related, 0, 3);
$idx = array_search($post['slug'], array_column($all, 'slug'), true);
$newer = $idx > 0 ? $all[$idx - 1] : null;
$older = $all[$idx + 1] ?? null;
$share = rawurlencode($post['title'] . ' ' . $url);

page_start([
    'title'     => $post['title'],
    'desc'      => $post['desc'],
    'path'      => '/blog/' . $post['slug'],
    'type'      => 'article',
    'published' => $post['date'] . 'T08:00:00+05:30',
    'modified'  => $post['updated'] . 'T08:00:00+05:30',
    'crumbs'    => [['Blog', '/blog'], [$post['title'], '/blog/' . $post['slug']]],
    'schema'    => array_values(array_filter([
        ['@type' => 'BlogPosting', 'headline' => $post['title'], 'description' => $post['desc'], 'url' => $url,
         'mainEntityOfPage' => $url, 'datePublished' => $post['date'], 'dateModified' => $post['updated'],
         'wordCount' => $post['words'], 'inLanguage' => 'en-IN', 'image' => canonical('/assets/og-image.png'),
         'keywords' => implode(', ', array_map(fn($t) => BLOG_TAGS[$t] ?? $t, $post['tags'])),
         'author' => ['@type' => 'Organization', 'name' => 'RevisionDeck Team', 'url' => canonical('/')],
         'publisher' => ['@type' => 'Organization', 'name' => 'RevisionDeck', 'logo' => ['@type' => 'ImageObject', 'url' => canonical('/assets/app-icon.png')]]],
        !empty($post['faq']) ? ['@type' => 'FAQPage', 'mainEntity' => array_map(fn($f) => ['@type' => 'Question', 'name' => $f[0],
            'acceptedAnswer' => ['@type' => 'Answer', 'text' => strip_tags($f[1])]], $post['faq'])] : null,
    ])),
]);
?>
  <article class="article">
    <header class="article-head">
      <div class="wrap narrow">
        <nav class="crumbs" aria-label="Breadcrumb"><a href="/">Home</a><span>/</span><a href="/blog">Blog</a><span>/</span>
          <a href="/blog?tag=<?= e($post['tags'][0]) ?>"><?= e(BLOG_TAGS[$post['tags'][0]] ?? '') ?></a></nav>
        <h1><?= e($post['title']) ?></h1>
        <p class="article-lead"><?= e($post['desc']) ?></p>
        <div class="article-meta">
          <span class="author"><img src="/assets/logo.svg" alt="" width="36" height="36"><span><b>RevisionDeck Team</b><small>Study guides for Indian exam aspirants</small></span></span>
          <span class="dot-sep">
            <time datetime="<?= e($post['date']) ?>"><?= blog_date($post['date']) ?></time>
            <?php if ($post['updated'] !== $post['date']): ?> · Updated <time datetime="<?= e($post['updated']) ?>"><?= blog_date($post['updated']) ?></time><?php endif; ?>
            · <?= $post['minutes'] ?> min read</span>
        </div>
      </div>
    </header>

    <div class="wrap article-layout">
      <aside class="article-toc" aria-label="On this page">
        <?php if (count($toc) > 1): ?>
        <div class="toc-box">
          <b>On this page</b>
          <ol><?php foreach ($toc as [$id, $text]): ?><li><a href="#<?= e($id) ?>"><?= e($text) ?></a></li><?php endforeach; ?></ol>
        </div>
        <?php endif; ?>
        <div class="share-box">
          <b>Share</b>
          <div>
            <a href="https://wa.me/?text=<?= $share ?>" target="_blank" rel="noopener" aria-label="Share on WhatsApp">WhatsApp</a>
            <a href="https://twitter.com/intent/tweet?text=<?= $share ?>" target="_blank" rel="noopener" aria-label="Share on X">X</a>
            <a href="https://www.linkedin.com/sharing/share-offsite/?url=<?= rawurlencode($url) ?>" target="_blank" rel="noopener" aria-label="Share on LinkedIn">LinkedIn</a>
            <button type="button" data-copy-link="<?= e($url) ?>">Copy link</button>
          </div>
        </div>
      </aside>

      <div class="prose">
        <?= $body ?>

        <?php if (!empty($post['faq'])): ?>
          <h2 id="faq">Frequently asked questions</h2>
          <div class="faq">
            <?php foreach ($post['faq'] as [$q, $a]): ?>
              <details><summary><?= e($q) ?></summary><p><?= $a ?></p></details>
            <?php endforeach; ?>
          </div>
        <?php endif; ?>

        <div class="article-cta">
          <div><b>Try it in RevisionDeck</b><p>Flashcards with spaced review, timed mock tests, AI question papers and a weekly study plan, built around your exam.</p></div>
          <a class="btn btn-primary" href="/download">Get the app</a>
        </div>

        <div class="article-tags"><?php foreach ($post['tags'] as $t): ?><a href="/blog?tag=<?= e($t) ?>">#<?= e(BLOG_TAGS[$t] ?? $t) ?></a><?php endforeach; ?></div>

        <nav class="article-nav" aria-label="More articles">
          <?php if ($newer): ?><a href="/blog/<?= e($newer['slug']) ?>"><small>← Newer</small><b><?= e($newer['title']) ?></b></a><?php else: ?><span></span><?php endif; ?>
          <?php if ($older): ?><a class="r" href="/blog/<?= e($older['slug']) ?>"><small>Older →</small><b><?= e($older['title']) ?></b></a><?php endif; ?>
        </nav>
      </div>
    </div>
  </article>

  <?php if ($related): ?>
  <section class="soft">
    <div class="wrap">
      <div class="section-head reveal"><span class="kicker">Keep reading</span><h2>Related articles</h2></div>
      <div class="post-grid"><?php foreach ($related as $p) echo blog_card($p); ?></div>
    </div>
  </section>
  <?php endif; ?>
<?php page_end();
