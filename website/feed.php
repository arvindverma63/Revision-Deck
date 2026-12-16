<?php
// RSS 2.0 feed of blog posts: /blog/feed.xml
require __DIR__ . '/_inc/blog.php';
header('Content-Type: application/rss+xml; charset=utf-8');
$posts = array_slice(blog_posts(), 0, 30);
$x = fn($s) => htmlspecialchars((string) $s, ENT_XML1 | ENT_QUOTES, 'UTF-8');
echo '<?xml version="1.0" encoding="UTF-8"?>', "\n";
?>
<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom">
<channel>
  <title>RevisionDeck Blog</title>
  <link><?= canonical('/blog') ?></link>
  <atom:link href="<?= canonical('/blog/feed.xml') ?>" rel="self" type="application/rss+xml"/>
  <description>Study techniques, exam strategy and planning guides for Indian exam aspirants.</description>
  <language>en-in</language>
  <?php if ($posts): ?><lastBuildDate><?= date(DATE_RSS, strtotime($posts[0]['updated'])) ?></lastBuildDate><?php endif; ?>
<?php foreach ($posts as $p): ?>
  <item>
    <title><?= $x($p['title']) ?></title>
    <link><?= canonical('/blog/' . $p['slug']) ?></link>
    <guid isPermaLink="true"><?= canonical('/blog/' . $p['slug']) ?></guid>
    <pubDate><?= date(DATE_RSS, strtotime($p['date'] . ' 08:00 Asia/Kolkata')) ?></pubDate>
    <description><?= $x($p['desc']) ?></description>
<?php foreach ($p['tags'] as $t): ?>    <category><?= $x(BLOG_TAGS[$t] ?? $t) ?></category>
<?php endforeach; ?>
  </item>
<?php endforeach; ?>
</channel>
</rss>
