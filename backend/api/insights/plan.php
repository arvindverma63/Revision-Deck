<?php
// Weekly AI study plan (Pro).
//
// GET  /api/insights/plan?v=2  → {plan|null, settings, has_settings, suggestions, builds_left, quiz_kind}
//                                A plan older than 7 days is rebuilt from the saved settings.
// POST /api/insights/plan
//   {action:"setup", settings:{...}}            save settings and build a new plan
//   {action:"settings", settings:{...}}         save settings only
//   {action:"adjust", plan_id, instruction}     AI rewrites the unfinished part ("make it lighter", "busy Friday")
//   {action:"edit", plan_id, op:add|update|delete|move|focus, ...}   manual edits
//   {plan_id, key, done}                        tick / untick a task (key = task id)
//   {regenerate:true}                           rebuild with the saved settings
//
// Without v=2 (app versions before the setup screen) GET returns the plan itself and builds one if needed.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';
require_once __DIR__ . '/../../utils/study_plan.php';

@set_time_limit(90);
$uid = authenticate();
$db  = getDB();
requirePro($db, $uid, 'The AI study plan');

$isPost = $_SERVER['REQUEST_METHOD'] === 'POST';
$input  = $isPost ? (json_decode(file_get_contents('php://input'), true) ?? []) : [];
$v2     = ($_GET['v'] ?? '') === '2' || isset($input['action']);
$action = (string) ($input['action'] ?? '');

$latest = function () use ($db, $uid) {
    $st = $db->prepare('SELECT * FROM study_plans WHERE user_id = ? ORDER BY id DESC LIMIT 1');
    $st->execute([$uid]);
    return $st->fetch() ?: null;
};
$ownPlan = function () use ($db, $uid, $input) {
    $st = $db->prepare('SELECT * FROM study_plans WHERE id = ? AND user_id = ?');
    $st->execute([(int) ($input['plan_id'] ?? 0), $uid]);
    $row = $st->fetch();
    if (!$row) sendError('Plan not found', 404);
    return $row;
};
$buildsLeft = function () use ($db, $uid): int {
    $st = $db->prepare('SELECT COUNT(*) FROM study_plans WHERE user_id = ? AND created_at > UTC_TIMESTAMP() - INTERVAL 1 DAY');
    $st->execute([$uid]);
    return max(0, PLAN_BUILDS_PER_DAY - (int) $st->fetchColumn());
};

$profile = loadAspirant($db, $uid);
[$settings, $hasSettings] = loadPlanSettings($db, $uid, $profile);

$build = function (array $settings) use ($db, $uid, $profile, $latest, $buildsLeft) {
    if ($buildsLeft() <= 0) sendError('You can build up to ' . PLAN_BUILDS_PER_DAY . ' plans a day. Try editing this one or asking AI to adjust it.', 429);
    $prev = $latest();
    try {
        return generateStudyPlan($db, $uid, $profile, computeTopicStats($db, $uid), $prev ? formatStudyPlan($prev) : null, $settings);
    } catch (RuntimeException $e) {
        sendError($e->getMessage(), 422);
    }
};

$respond = function (?array $row) use ($db, $uid, $profile, &$settings, &$hasSettings, $buildsLeft) {
    sendSuccess([
        'plan'         => $row ? formatStudyPlan($row) : null,
        'settings'     => $settings,
        'has_settings' => $hasSettings,
        'quiz_kind'    => planDefaultQuizKind($profile['exam'] ?? ''),
        'exam'         => $profile['exam'] ?? '',
        'suggestions'  => planTopicSuggestions($db, $uid, $profile, computeTopicStats($db, $uid)),
        'builds_left'  => $buildsLeft(),
    ]);
};

// ---- Tick / untick ----
if ($isPost && isset($input['plan_id'], $input['key']) && $action === '') {
    $row = $ownPlan();
    $key = (string) $input['key'];
    if (!preg_match('/^[\w.]{1,20}$/', $key)) sendError('Invalid task');
    $done = json_decode((string) $row['done'], true) ?: [];
    if (!empty($input['done'])) $done[$key] = true; else unset($done[$key]);
    $db->prepare('UPDATE study_plans SET done = ? WHERE id = ?')->execute([json_encode((object) $done), $row['id']]);
    $row['done'] = json_encode((object) $done);
    sendSuccess(formatStudyPlan($row));
}

switch ($action) {
    case 'settings':
        $settings = cleanPlanSettings((array) ($input['settings'] ?? []), $profile);
        savePlanSettings($db, $uid, $settings);
        $hasSettings = true;
        $respond($latest());

    case 'setup':
        $settings = cleanPlanSettings((array) ($input['settings'] ?? []), $profile);
        savePlanSettings($db, $uid, $settings);
        $hasSettings = true;
        $respond($build($settings));

    case 'adjust':
        $row = $ownPlan();
        $instruction = mb_substr(trim((string) ($input['instruction'] ?? '')), 0, 300);
        if ($instruction === '') sendError('Tell the AI what to change');
        if (formatStudyPlan($row)['adjusts_left'] <= 0) sendError('You can ask AI to adjust a plan ' . PLAN_ADJUSTS_PER_DAY . ' times a day. You can still edit tasks yourself.', 429);
        try {
            $row = adjustStudyPlan($db, $row, $profile, $settings, $instruction);
        } catch (RuntimeException $e) {
            sendError($e->getMessage(), 422);
        }
        $respond($row);

    case 'edit':
        $row = $ownPlan();
        try {
            $row = editStudyPlan($db, $row, $input);
        } catch (InvalidArgumentException $e) {
            sendError($e->getMessage());
        }
        $respond($row);
}

// ---- Read (and rebuild when stale or asked) ----
$row   = $latest();
$stale = $row && strtotime($row['created_at'] . ' UTC') < time() - 7 * 86400;
$force = !empty($input['regenerate']);

if ($v2) {
    // New app: never build before the student has set things up, unless they already had a plan.
    if ($force || ($stale && ($hasSettings || $row))) $row = $build($settings);
    $respond($row);
}

// Old app: build when there is no plan or it's stale.
if ($force && $row && strtotime($row['created_at'] . ' UTC') > time() - 86400) {
    sendError('You can rebuild your plan once a day. It also refreshes itself every week.', 429);
}
if (!$row || $stale || $force) $row = $build($settings);
sendSuccess(formatStudyPlan($row));
