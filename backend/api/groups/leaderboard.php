<?php
// GET /api/groups/leaderboard?group_id=  — this week's ranking (since Monday 00:00 UTC) for a study group.
// Points: 10 per correct group quiz / battle answer, 5 per check-in, 1 per 5 flashcards known.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
if ($groupId <= 0) sendError('group_id is required');

$db = getDB();
assertGroupMember($db, $groupId, $uid);

$weekStart = gmdate('Y-m-d 00:00:00', strtotime('monday this week UTC'));

$st = $db->prepare(
    "SELECT u.id, COALESCE(NULLIF(TRIM(u.name), ''), 'Student') AS name, u.avatar_url, " . proActiveSql('u') . " AS is_pro,
        (SELECT COUNT(*) FROM group_poll_votes v JOIN group_polls p ON p.id = v.poll_id
          WHERE p.group_id = gm.group_id AND p.poll_type = 'quiz' AND v.user_id = u.id
            AND v.opt_index = p.correct_option AND p.created_at >= ?) AS quiz_correct,
        (SELECT COUNT(DISTINCT v.poll_id) FROM group_poll_votes v JOIN group_polls p ON p.id = v.poll_id
          WHERE p.group_id = gm.group_id AND p.poll_type = 'quiz' AND v.user_id = u.id AND p.created_at >= ?) AS quiz_answered,
        (SELECT COUNT(*) FROM checkins c WHERE c.group_id = gm.group_id AND c.user_id = u.id AND c.date >= DATE(?)) AS checkins,
        (SELECT COALESCE(SUM(ps.known), 0) FROM practice_sessions ps WHERE ps.user_id = u.id AND ps.created_at >= ?) AS cards_known
     FROM group_members gm JOIN users u ON u.id = gm.user_id
     WHERE gm.group_id = ?"
);
$st->execute([$weekStart, $weekStart, $weekStart, $weekStart, $groupId]);

$rows = array_map(function ($r) use ($uid) {
    $points = 10 * (int) $r['quiz_correct'] + 5 * (int) $r['checkins'] + intdiv((int) $r['cards_known'], 5);
    return [
        'user_id'       => $r['id'],
        'name'          => $r['name'],
        'avatar_url'    => $r['avatar_url'] ?: null,
        'is_pro'        => (bool) $r['is_pro'],
        'is_me'         => $r['id'] === $uid,
        'points'        => $points,
        'quiz_correct'  => (int) $r['quiz_correct'],
        'quiz_answered' => (int) $r['quiz_answered'],
        'checkins'      => (int) $r['checkins'],
        'cards_known'   => (int) $r['cards_known'],
    ];
}, $st->fetchAll());
usort($rows, fn($a, $b) => $b['points'] <=> $a['points'] ?: $b['quiz_correct'] <=> $a['quiz_correct'] ?: strcmp($a['name'], $b['name']));
foreach ($rows as $i => &$r) $r['rank'] = $i + 1;
unset($r);

$battles = 0;
try {
    $bs = $db->prepare("SELECT COUNT(*) FROM group_messages WHERE group_id = ? AND msg_type = 'battle' AND created_at >= ?");
    $bs->execute([$groupId, $weekStart]);
    $battles = (int) $bs->fetchColumn();
} catch (PDOException $e) {}

sendSuccess([
    'week_start'   => gmdate('Y-m-d\TH:i:s\Z', strtotime($weekStart . ' UTC')),
    'week_ends'    => gmdate('Y-m-d\TH:i:s\Z', strtotime($weekStart . ' UTC') + 7 * 86400),
    'battles'      => $battles,
    'can_battle'   => isUserPro($db, $uid),
    'leaderboard'  => $rows,
]);
