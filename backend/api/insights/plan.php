<?php
// GET  /api/insights/plan                    — this week's plan (a new one is generated when the last is 7+ days old)
// POST /api/insights/plan { regenerate: true } — rebuild now (once per day)
// POST /api/insights/plan { plan_id, key: "day.task", done: bool } — tick a task
// Pro only.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/insights.php';

@set_time_limit(90);
$uid = authenticate();
$db  = getDB();
requirePro($db, $uid, 'The AI study plan');

$input = $_SERVER['REQUEST_METHOD'] === 'POST' ? (json_decode(file_get_contents('php://input'), true) ?? []) : [];

$latest = function () use ($db, $uid) {
    $st = $db->prepare('SELECT * FROM study_plans WHERE user_id = ? ORDER BY id DESC LIMIT 1');
    $st->execute([$uid]);
    return $st->fetch() ?: null;
};

// Tick / untick a task.
if (isset($input['plan_id'], $input['key'])) {
    $st = $db->prepare('SELECT * FROM study_plans WHERE id = ? AND user_id = ?');
    $st->execute([(int) $input['plan_id'], $uid]);
    $row = $st->fetch();
    if (!$row) sendError('Plan not found', 404);
    $key = (string) $input['key'];
    if (!preg_match('/^\d{1,2}\.\d{1,2}$/', $key)) sendError('Invalid task');
    $done = json_decode((string) $row['done'], true) ?: [];
    if (!empty($input['done'])) $done[$key] = true; else unset($done[$key]);
    $db->prepare('UPDATE study_plans SET done = ? WHERE id = ?')->execute([json_encode((object) $done), $row['id']]);
    $row['done'] = json_encode($done);
    sendSuccess(formatStudyPlan($row));
}

$row = $latest();
$stale = !$row || strtotime($row['created_at'] . ' UTC') < time() - 7 * 86400;
$force = !empty($input['regenerate']);
if ($force && $row && strtotime($row['created_at'] . ' UTC') > time() - 86400) {
    sendError('You can rebuild your plan once a day. It also refreshes itself every week.', 429);
}

if ($stale || $force) {
    $profile = loadAspirant($db, $uid);
    try {
        $row = generateStudyPlan($db, $uid, $profile, computeTopicStats($db, $uid), $row ? formatStudyPlan($row) : null);
    } catch (RuntimeException $e) {
        sendError($e->getMessage(), 422);
    }
}
sendSuccess(formatStudyPlan($row));
