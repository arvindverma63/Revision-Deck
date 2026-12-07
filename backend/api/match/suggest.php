<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid = authenticate();
$db  = getDB();

$stmt = $db->prepare(
    'SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
            u.lat, u.lng, u.level, u.study_time, u.study_style, u.streak,
            ap.branch AS aspirant_branch
     FROM users u
     LEFT JOIN aspirant_profiles ap ON ap.user_id = u.id
     WHERE u.id = ?'
);
$stmt->execute([$uid]);
$me = $stmt->fetch();

if (!$me) {
    sendError('User profile not found. Complete onboarding first.', 404);
}

// Fetch all active non-rejected study partners so same-field peers appear first
// and other aspirants still show underneath rather than returning an empty list.
$stmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
            u.lat, u.lng, u.level, u.study_time, u.study_style, u.streak, u.last_active,
            ap.branch AS aspirant_branch,
            (SELECT m.status FROM matches m
             WHERE (m.user_id = ? AND m.matched_user_id = u.id)
                OR (m.matched_user_id = ? AND m.user_id = u.id)
             ORDER BY m.id DESC LIMIT 1) AS match_status,
            (SELECT m.user_id FROM matches m
             WHERE (m.user_id = ? AND m.matched_user_id = u.id)
                OR (m.matched_user_id = ? AND m.user_id = u.id)
             ORDER BY m.id DESC LIMIT 1) AS match_initiator
     FROM users u
     LEFT JOIN aspirant_profiles ap ON ap.user_id = u.id
     WHERE u.id != ?
       AND u.name IS NOT NULL AND TRIM(u.name) != ''
       AND NOT EXISTS (
           SELECT 1 FROM matches mr
           WHERE mr.status = 'rejected'
             AND ((mr.user_id = ? AND mr.matched_user_id = u.id)
               OR (mr.matched_user_id = ? AND mr.user_id = u.id))
       )
     ORDER BY u.last_active DESC
     LIMIT 80"
);
$stmt->execute([$uid, $uid, $uid, $uid, $uid, $uid, $uid]);
$candidates = $stmt->fetchAll();

function normField(?string $value): string {
    return strtolower(trim((string) $value));
}

function evaluatePartnerMatch(array $me, array $other): array {
    $myExam    = normField($me['exam'] ?? '');
    $otherExam = normField($other['exam'] ?? '');
    $sameExam  = $myExam !== '' && $myExam !== 'other' && $myExam === $otherExam;

    $myBranch    = normField($me['aspirant_branch'] ?? '');
    $otherBranch = normField($other['aspirant_branch'] ?? '');
    $sameBranch  = $myBranch !== '' && $otherBranch !== '' &&
        ($myBranch === $otherBranch || str_contains($myBranch, $otherBranch) || str_contains($otherBranch, $myBranch));

    $sameField = $sameExam || $sameBranch;

    $score = $sameExam ? 45 : ($sameBranch ? 35 : 15);
    if ($sameExam && $sameBranch) {
        $score += 10;
    }

    if (!empty($me['lat']) && !empty($other['lat'])) {
        $km = sqrt(
            pow(((float) $me['lat'] - (float) $other['lat']) * 111, 2) +
            pow(((float) $me['lng'] - (float) $other['lng']) * 111 * cos(deg2rad((float) $me['lat'])), 2)
        );
        $score += $km <= 10 ? 20 : ($km <= 30 ? 10 : 0);
    } elseif (normField($me['city'] ?? '') !== '' && normField($me['city'] ?? '') === normField($other['city'] ?? '')) {
        $score += 12;
    }

    if (!empty($me['target_year']) && !empty($other['target_year']) && (int) $me['target_year'] === (int) $other['target_year']) {
        $score += 10;
    }
    if (!empty($me['level']) && $me['level'] === ($other['level'] ?? '')) {
        $score += 8;
    }
    if (!empty($me['study_time']) && $me['study_time'] === ($other['study_time'] ?? '')) {
        $score += 4;
    }
    if (!empty($me['study_style']) && $me['study_style'] === ($other['study_style'] ?? '')) {
        $score += 3;
    }

    return [
        'same_field' => $sameField,
        'score'      => min($score, 100),
    ];
}

$scored = array_map(function ($c) use ($me, $uid) {
    $eval      = evaluatePartnerMatch($me, $c);
    $status    = $c['match_status'] ?? null;
    $initiator = $c['match_initiator'] ?? null;
    $direction = $status ? ($initiator === $uid ? 'outgoing' : 'incoming') : null;
    unset($c['match_status'], $c['match_initiator'], $c['aspirant_branch']);
    return [
        'user'            => $c,
        'score'           => $eval['score'],
        'same_field'      => $eval['same_field'],
        'match_status'    => $status,
        'match_direction' => $direction,
    ];
}, $candidates);

usort($scored, function ($a, $b) {
    $inA = ($a['match_status'] === 'pending' && $a['match_direction'] === 'incoming') ? 1 : 0;
    $inB = ($b['match_status'] === 'pending' && $b['match_direction'] === 'incoming') ? 1 : 0;
    if ($inA !== $inB) {
        return $inB <=> $inA;
    }
    $fieldCmp = ((int) $b['same_field']) <=> ((int) $a['same_field']);
    if ($fieldCmp !== 0) {
        return $fieldCmp;
    }
    $scoreCmp = $b['score'] <=> $a['score'];
    if ($scoreCmp !== 0) {
        return $scoreCmp;
    }
    return strcmp((string) ($b['user']['last_active'] ?? ''), (string) ($a['user']['last_active'] ?? ''));
});

sendSuccess(array_slice($scored, 0, 30), 'Study partners loaded');
