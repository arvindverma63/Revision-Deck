<?php
// POST /api/posts/create {body, category, exam, image_url?}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/posts.php';

$uid      = authenticate();
$input    = json_decode(file_get_contents('php://input'), true) ?: [];
$body     = trim((string) ($input['body'] ?? ''));
$category = (string) ($input['category'] ?? 'general');
$exam     = trim((string) ($input['exam'] ?? ''));
$imageUrl = trim((string) ($input['image_url'] ?? ''));

if ($body === '' && $imageUrl === '') sendError('Write something or add a photo');
if (mb_strlen($body, 'UTF-8') > POST_MAX_CHARS) sendError('Post is too long (max ' . POST_MAX_CHARS . ' characters)');
if (!in_array($category, POST_CATEGORIES, true)) $category = 'general';
if (mb_strlen($exam, 'UTF-8') > 60) $exam = mb_substr($exam, 0, 60, 'UTF-8');
if ($imageUrl !== '' && (!preg_match('#^https?://#i', $imageUrl) || mb_strlen($imageUrl, 'UTF-8') > 500)) {
    sendError('Invalid image_url');
}

$db = getDB();
assertPostRate($db, 'posts', $uid, 10, 60, 'posting');

if ($exam === '') {
    $st = $db->prepare('SELECT exam FROM users WHERE id = ?');
    $st->execute([$uid]);
    $exam = (string) ($st->fetchColumn() ?: '');
}

$db->prepare(
    'INSERT INTO posts (user_id, exam, category, body, image_url, created_at) VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())'
)->execute([$uid, $exam, $category, $body, $imageUrl !== '' ? $imageUrl : null]);
$id = (int) $db->lastInsertId();

$st = $db->prepare(postSelectSql() . ' WHERE p.id = ?');
$st->execute([$uid, $id]);
sendSuccess(['post' => formatPostRow($st->fetch(), $uid)], 'Posted');
