<?php
// One-time test user seeder — delete after running
require_once __DIR__ . '/config/db.php';

$uid   = 'test_user_rd_2026';
$phone = '+919999999999';
$name  = 'Test User Dev';
$exam  = 'GATE';

$stmt = $pdo->prepare(
    "INSERT IGNORE INTO users (id, name, phone, exam, target_year, city)
     VALUES (?, ?, ?, ?, 2027, 'Mumbai')"
);
$stmt->execute([$uid, $name, $phone, $exam]);

echo $stmt->rowCount() > 0
    ? "Test user seeded OK\n"
    : "Already exists (or insert skipped)\n";
