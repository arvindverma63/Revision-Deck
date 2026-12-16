<?php
// Public website contact form. No auth; protected by a honeypot field and a per-IP rate limit.
// POST {name, email, phone?, topic, message, page?, website(honeypot)}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../utils/response.php';

$input = json_decode(file_get_contents('php://input'), true) ?: [];

// Bots fill every field; humans never see "website".
if (trim((string) ($input['website'] ?? '')) !== '') sendSuccess([], 'Thanks!');

$name    = trim(preg_replace('/\s+/u', ' ', (string) ($input['name'] ?? '')));
$email   = trim((string) ($input['email'] ?? ''));
$phone   = trim((string) ($input['phone'] ?? ''));
$topic   = (string) ($input['topic'] ?? 'general');
$message = trim((string) ($input['message'] ?? ''));
$page    = mb_substr(trim((string) ($input['page'] ?? '')), 0, 160);

if ($name === '' || mb_strlen($name) > 100) sendError('Please enter your name.');
if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 190) sendError('Please enter a valid email address.');
if ($phone !== '') {
    $digits = preg_replace('/\D+/', '', $phone);
    if (strlen($digits) < 8 || strlen($digits) > 15 || !preg_match('/^[+\d][\d\s\-()]*$/', $phone)) {
        sendError('Please enter a valid phone number, or leave it empty.');
    }
    $phone = mb_substr($phone, 0, 30);
}
if (mb_strlen($message) < 10) sendError('Please write a little more so we can help (at least 10 characters).');
if (mb_strlen($message) > 4000) sendError('Message is too long (4000 characters max).');
if (!in_array($topic, ['account', 'payment', 'report', 'feedback', 'general'], true)) $topic = 'general';
if ($page !== '' && !preg_match('#^/[\w\-/?=&.%]*$#', $page)) $page = '';

// REMOTE_ADDR only: X-Forwarded-For is client-controlled and would let anyone dodge the limit.
$ipHash = hash('sha256', ($_SERVER['REMOTE_ADDR'] ?? '') . '|' . ($_ENV['JWT_SECRET'] ?? ''));
$agent  = mb_substr((string) ($_SERVER['HTTP_USER_AGENT'] ?? ''), 0, 255);

$db = getDB();
$st = $db->prepare('SELECT COUNT(*) FROM contact_messages WHERE ip_hash = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 1 HOUR');
$st->execute([$ipHash]);
if ((int) $st->fetchColumn() >= 5) sendError('Too many messages. Please try again in an hour.', 429);

try {
    $db->prepare('INSERT INTO contact_messages (name, email, phone, topic, message, page, user_agent, ip_hash, created_at)
                  VALUES (?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())')
       ->execute([$name, $email, $phone ?: null, $topic, $message, $page ?: null, $agent ?: null, $ipHash]);
} catch (PDOException $e) {
    // Before migration 033: store the basics.
    $db->prepare('INSERT INTO contact_messages (name, email, topic, message, ip_hash, created_at) VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())')
       ->execute([$name, $email, $topic, ($phone !== '' ? "Phone: $phone\n\n" : '') . $message, $ipHash]);
}

sendSuccess(['id' => (int) $db->lastInsertId()], 'Thanks! Your message has reached our team. We usually reply within 1–2 business days.');
