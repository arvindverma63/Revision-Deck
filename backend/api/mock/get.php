<?php
// GET /api/mock/get?id=  — an active test (questions without answers, to resume) or a submitted test's report.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/mock.php';

$uid = authenticate();
$db  = getDB();
$row = loadMockTest($db, (int) ($_GET['id'] ?? 0), $uid);

if ($row['status'] === 'submitted') {
    sendSuccess(mockReport($row, isUserPro($db, $uid)));
}
sendSuccess(mockSummary($row) + ['questions' => mockPublicQuestions(json_decode($row['questions'], true) ?: [])]);
