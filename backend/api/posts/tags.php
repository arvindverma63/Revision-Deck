<?php
// GET /api/posts/tags?exam=  → trending hashtags from the last 30 days: {tags: [{tag, count}]} (top 15).
// Scans recent visible post bodies; cheap at Threads' scale and needs no extra table.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

authenticate();
$db   = getDB();
$exam = trim((string) ($_GET['exam'] ?? ''));

$sql = "SELECT body FROM posts WHERE status = 'visible' AND created_at > UTC_TIMESTAMP() - INTERVAL 30 DAY AND body LIKE '%#%'";
$params = [];
if ($exam !== '') { $sql .= ' AND exam = ?'; $params[] = mb_substr($exam, 0, 60); }
$st = $db->prepare($sql . ' ORDER BY id DESC LIMIT 500');
$st->execute($params);

$counts = [];
foreach ($st->fetchAll(PDO::FETCH_COLUMN) as $body) {
    foreach (extractHashtags((string) $body) as $tag) $counts[$tag] = ($counts[$tag] ?? 0) + 1;
}
arsort($counts);
$tags = [];
foreach (array_slice($counts, 0, 15, true) as $tag => $n) $tags[] = ['tag' => (string) $tag, 'count' => $n];

sendSuccess(['tags' => $tags]);
