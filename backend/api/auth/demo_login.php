<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/demo_auth.php';

$input    = json_decode(file_get_contents('php://input'), true) ?? [];
$email    = strtolower(trim((string) ($input['email'] ?? '')));
$password = (string) ($input['password'] ?? '');

$expectedEmail = strtolower(trim((string) ($_ENV['REVIEW_DEMO_EMAIL'] ?? 'reviewer@revisiondeck.app')));
$envPass       = (string) ($_ENV['REVIEW_DEMO_PASSWORD'] ?? '');
$fallbackHash  = '$2y$10$.Oo1snvKvdawO45wGWdPTuzdsO0yKVxxh1Q7H9U9uLt5Eqt0j7hYi';

$emailOk = $email !== '' && hash_equals($expectedEmail, $email);
$passOk  = $envPass !== ''
    ? hash_equals($envPass, $password)
    : password_verify($password, $fallbackHash);

if (!$emailOk || !$passOk) {
    sendError('Invalid reviewer email or password', 401);
}

$reviewerUid = 'reviewer_play_2026';
$db          = getDB();

// Ensure Pro-enabled reviewer account exists (hidden from public partner search via is_public = 0)
$stmt = $db->prepare('SELECT id FROM users WHERE id = ?');
$stmt->execute([$reviewerUid]);
if (!$stmt->fetch()) {
    $db->prepare(
        'INSERT INTO users (id, name, email, phone, exam, target_year, city, level, study_time, study_style, streak, is_public, is_pro, pro_expires_at)
         VALUES (?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, 0, 1, ?)'
    )->execute([
        $reviewerUid,
        'Play Reviewer',
        $expectedEmail,
        'GATE',
        (int) date('Y') + 1,
        'Bengaluru',
        'intermediate',
        'morning',
        'solo',
        5,
        '2030-12-31 23:59:59',
    ]);
} else {
    $db->prepare(
        'UPDATE users SET is_pro = 1, pro_expires_at = GREATEST(COALESCE(pro_expires_at, \'2030-12-31 23:59:59\'), \'2030-12-31 23:59:59\'), is_public = 0 WHERE id = ?'
    )->execute([$reviewerUid]);
}

// Seed aspirant profile & a starter deck if empty so all sections are ready on first login
try {
    $db->prepare(
        'INSERT IGNORE INTO aspirant_profiles (user_id, exam, target_year, branch, attempt, daily_hours, preferred_language, goal)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
    )->execute([$reviewerUid, 'GATE', (int) date('Y') + 1, 'Computer Science', 1, 4, 'english', 'Top 100 AIR']);
} catch (Throwable $e) {
}

$deckCountStmt = $db->prepare('SELECT COUNT(*) FROM decks WHERE user_id = ?');
$deckCountStmt->execute([$reviewerUid]);
if ((int) $deckCountStmt->fetchColumn() === 0) {
    $sampleCards = [
        ['What is the time complexity of Dijkstra\'s algorithm with a binary heap?', 'O((V + E) log V), where V is vertices and E is edges.'],
        ['Which normal form removes partial dependencies on a composite key?', 'Second Normal Form (2NF).'],
        ['What condition causes Belady\'s anomaly in page replacement?', 'Increasing the number of page frames increases page faults (occurs in FIFO).'],
        ['State Bayes\' Theorem formula.', 'P(A|B) = P(B|A) * P(A) / P(B)'],
        ['Which OSI layer handles end-to-end reliable transport and flow control?', 'Transport Layer (Layer 4, e.g. TCP).'],
    ];
    $db->prepare(
        'INSERT INTO decks (user_id, title, exam, subject, is_public, card_count) VALUES (?, ?, ?, ?, 0, ?)'
    )->execute([$reviewerUid, 'GATE CS Core Concepts', 'GATE', 'Computer Science', count($sampleCards)]);
    $deckId = (int) $db->lastInsertId();
    $cardIns = $db->prepare('INSERT INTO cards (deck_id, question, answer, difficulty) VALUES (?, ?, ?, ?)');
    foreach ($sampleCards as [$q, $a]) {
        $cardIns->execute([$deckId, $q, $a, 'medium']);
    }
}

$uStmt = $db->prepare('SELECT id, name, email, exam, target_year, city, is_pro, pro_expires_at FROM users WHERE id = ?');
$uStmt->execute([$reviewerUid]);
$user  = $uStmt->fetch();
$token = issueDemoToken($reviewerUid);

sendSuccess([
    'token' => $token,
    'uid'   => $reviewerUid,
    'user'  => $user,
], 'Reviewer signed in');
