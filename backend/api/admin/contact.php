<?php
// Admin: one contact message, the matching app user (same email) and other messages from the same sender.
// GET /api/admin/contact?id=
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();
$id = (int) ($_GET['id'] ?? 0);

$st = $db->prepare('SELECT * FROM contact_messages WHERE id = ?');
$st->execute([$id]);
$m = $st->fetch();
if (!$m) sendError('Message not found', 404);
unset($m['ip_hash']);

$st = $db->prepare('SELECT id, name, avatar_url, exam, city, phone, created_at, last_active, ' . ADMIN_PRO_SQL . ' AS pro
                    FROM users u WHERE u.email = ? LIMIT 1');
$st->execute([$m['email']]);
$user = $st->fetch() ?: null;
if ($user) $user['pro'] = (bool) $user['pro'];

$st = $db->prepare('SELECT id, topic, status, LEFT(message, 140) AS message, created_at FROM contact_messages
                    WHERE email = ? AND id <> ? ORDER BY id DESC LIMIT 10');
$st->execute([$m['email'], $id]);

sendSuccess(['message' => $m, 'user' => $user, 'history' => $st->fetchAll()]);