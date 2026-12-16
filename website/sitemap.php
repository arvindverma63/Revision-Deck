<?php
// XML sitemap: /sitemap.xml (rewritten here by .htaccess). Static pages plus every blog post.
require __DIR__ . '/_inc/blog.php';
header('Content-Type: application/xml; charset=utf-8');

$mtime = fn(string $file) => is_file(__DIR__ . "/$file") ? gmdate('Y-m-d', filemtime(__DIR__ . "/$file")) : gmdate('Y-m-d');
$pages = [
    ['/', 'index.php', '1.0', 'weekly'], ['/features', 'features.php', '0.9', 'monthly'], ['/ai-tools', 'ai-tools.php', '0.9', 'monthly'],
    ['/exams', 'exams.php', '0.8', 'monthly'], ['/pricing', 'pricing.php', '0.8', 'monthly'], ['/download', 'download.php', '0.8', 'monthly'],
    ['/blog', 'blog.php', '0.8', 'weekly'], ['/faq', 'faq.php', '0.7', 'monthly'], ['/contact', 'contact.php', '0.5', 'yearly'],
    ['/privacy', 'privacy.php', '0.3', 'yearly'], ['/terms', 'terms.php', '0.3', 'yearly'], ['/refund', 'refund.php', '0.3', 'yearly'],
];
$posts = blog_posts();
echo '<?xml version="1.0" encoding="UTF-8"?>', "\n";
?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
<?php foreach ($pages as [$path, $file, $prio, $freq]):
    $last = $path === '/blog' && $posts ? $posts[0]['updated'] : $mtime($file); ?>
  <url><loc><?= canonical($path) ?></loc><lastmod><?= $last ?></lastmod><changefreq><?= $freq ?></changefreq><priority><?= $prio ?></priority></url>
<?php endforeach; ?>
<?php foreach (array_keys(BLOG_TAGS) as $tag): if (!array_filter($posts, fn($p) => in_array($tag, $p['tags'], true))) continue; ?>
  <url><loc><?= canonical('/blog?tag=' . $tag) ?></loc><changefreq>weekly</changefreq><priority>0.4</priority></url>
<?php endforeach; ?>
<?php foreach ($posts as $p): ?>
  <url><loc><?= canonical('/blog/' . $p['slug']) ?></loc><lastmod><?= $p['updated'] ?></lastmod><changefreq>monthly</changefreq><priority>0.7</priority></url>
<?php endforeach; ?>
</urlset>
