<?php
// Public website contact form. No auth; protected by a honeypot field and a per-IP rate limit.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../utils/response.php';

$input = json_decode(file_get_contents('php://input'), true) ?: [];

// Bots fill every field; humans never see "website".
if (trim((string) ($input['website'] ?? '')) !== '') sendSuccess([], 'Thanks!');

$name    = trim((string) ($input['name'] ?? ''));
$email   = trim((string) ($input['email'] ?? ''));
$topic   = (string) ($input['topic'] ?? 'general');
$message = trim((string) ($input['message'] ?? ''));

if ($name === '' || mb_strlen($name) > 100) sendError('Please enter your name.');
if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 190) sendError('Please enter a valid email address.');
if (mb_strlen($message) < 10) sendError('Please write a little more so we can help (at least 10 characters).');
if (mb_strlen($message) > 4000) sendError('Message is too long (4000 characters max).');
if (!in_array($topic, ['account', 'payment', 'report', 'feedback', 'general'], true)) $topic = 'general';

// REMOTE_ADDR only: X-Forwarded-For is client-controlled and would let anyone dodge the limit.
$ipHash = hash('sha256', ($_SERVER['REMOTE_ADDR'] ?? '') . '|' . ($_ENV['JWT_SECRET'] ?? ''));

$db = getDB();
$st = $db->prepare('SELECT COUNT(*) FROM contact_messages WHERE ip_hash = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 1 HOUR');
$st->execute([$ipHash]);
if ((int) $st->fetchColumn() >= 5) sendError('Too many messages. Please try again in an hour.', 429);

$db->prepare('INSERT INTO contact_messages (name, email, topic, message, ip_hash, created_at) VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())')
   ->execute([$name, $email, $topic, $message, $ipHash]);

sendSuccess([], 'Thanks! We usually reply within 1–2 business days.');
