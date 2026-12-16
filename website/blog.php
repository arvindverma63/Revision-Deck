<?php
require __DIR__ . '/_inc/blog.php';

$all  = blog_posts();
$tag  = (string) ($_GET['tag'] ?? '');
if ($tag !== '' && !isset(BLOG_TAGS[$tag])) $tag = '';
$list = $tag === '' ? $all : array_values(array_filter($all, fn($p) => in_array($tag, $p['tags'], true)));
$pages = max(1, (int) ceil(count($list) / BLOG_PER_PAGE));
$page  = min($pages, max(1, (int) ($_GET['page'] ?? 1)));
$shown = array_slice($list, ($page - 1) * BLOG_PER_PAGE, BLOG_PER_PAGE);
// The newest post is featured on the first page of "All articles".
$featured = ($tag === '' && $page === 1 && $shown) ? array_shift($shown) : null;

$q = fn(array $over) => '/blog' . (($s = http_build_query(array_filter(['tag' => $tag, 'page' => null] + $over, fn($v) => $v !== null && $v !== '' && $v !== 1))) ? '?' . $s : '');
$path = $q(['page' => $page]);
$title = $tag !== '' ? BLOG_TAGS[$tag] . ' articles' : 'Blog';

page_start([
    'title'  => $title . ($page > 1 ? " (page $page)" : ''),
    'desc'   => $tag !== ''
        ? 'Articles about ' . strtolower(BLOG_TAGS[$tag]) . ' for JEE, NEET, GATE, UPSC, SSC and CA aspirants, from the RevisionDeck team.'
        : 'Study techniques, exam strategy and planning guides for JEE, NEET, GATE, UPSC, SSC and CA aspirants: spaced repetition, flashcards, mock test analysis and more.',
    'path'   => $path,
    'crumbs' => array_values(array_filter([['Blog', '/blog'], $tag !== '' ? [BLOG_TAGS[$tag], $q([])] : null])),
    'schema' => ['@type' => 'Blog', 'name' => 'RevisionDeck Blog', 'url' => canonical('/blog'), 'inLanguage' => 'en-IN',
        'blogPost' => array_map(fn($p) => ['@type' => 'BlogPosting', 'headline' => $p['title'], 'url' => canonical('/blog/' . $p['slug']),
            'datePublished' => $p['date']], array_slice($all, 0, 10))],
    'head'   => ($page > 1 ? '<link rel="prev" href="' . e(canonical($q(['page' => $page - 1]))) . '">' : '')
              . ($page < $pages ? '<link rel="next" href="' . e(canonical($q(['page' => $page + 1]))) . '">' : ''),
]);
page_hero('RevisionDeck Blog', $tag !== '' ? e(BLOG_TAGS[$tag]) : 'Study <span class="grad">smarter</span>, not longer',
    'Practical guides on revision, exam strategy and planning for India\'s competitive exams.');
?>
  <section class="tight">
    <div class="wrap">
      <nav class="tag-filter" aria-label="Filter by topic">
        <a href="/blog" class="<?= $tag === '' ? 'on' : '' ?>">All articles <span><?= count($all) ?></span></a>
        <?php foreach (BLOG_TAGS as $id => $label):
            $n = count(array_filter($all, fn($p) => in_array($id, $p['tags'], true)));
            if (!$n) continue; ?>
          <a href="/blog?tag=<?= e($id) ?>" class="<?= $tag === $id ? 'on' : '' ?>"><?= e($label) ?> <span><?= $n ?></span></a>
        <?php endforeach; ?>
      </nav>

      <?php if ($featured): ?>
        <?= blog_card($featured, true) ?>
      <?php endif; ?>

      <?php if ($shown): ?>
        <div class="post-grid"><?php foreach ($shown as $p) echo blog_card($p); ?></div>
      <?php elseif (!$featured): ?>
        <p class="fine">No articles here yet. <a href="/blog">See all articles</a></p>
      <?php endif; ?>

      <?php if ($pages > 1): ?>
        <nav class="blog-pager" aria-label="Pagination">
          <?php if ($page > 1): ?><a href="<?= e($q(['page' => $page - 1])) ?>" rel="prev">← Newer</a><?php endif; ?>
          <?php for ($i = 1; $i <= $pages; $i++): ?>
            <a href="<?= e($q(['page' => $i])) ?>" class="<?= $i === $page ? 'on' : '' ?>" <?= $i === $page ? 'aria-current="page"' : '' ?>><?= $i ?></a>
          <?php endfor; ?>
          <?php if ($page < $pages): ?><a href="<?= e($q(['page' => $page + 1])) ?>" rel="next">Older →</a><?php endif; ?>
        </nav>
      <?php endif; ?>
    </div>
  </section>
<?php cta_band('Put these techniques to work', 'RevisionDeck builds flashcards, mock tests and study plans around your exam. Free to start.'); page_end();
