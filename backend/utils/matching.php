<?php
/**
 * Shared partner matching, scoring, and field-prioritization helpers.
 */

function normPartnerField(?string $value): string {
    return strtolower(trim((string) $value));
}

function fetchMatchViewer(PDO $db, string $uid): ?array {
    $stmt = $db->prepare(
        'SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.area,
                u.lat, u.lng, u.level, u.study_time, u.study_style, u.streak, u.is_public,
                ap.branch AS aspirant_branch
         FROM users u
         LEFT JOIN aspirant_profiles ap ON ap.user_id = u.id
         WHERE u.id = ?'
    );
    $stmt->execute([$uid]);
    return $stmt->fetch() ?: null;
}

function evaluatePartnerMatch(array $me, array $other): array {
    $myExam    = normPartnerField($me['exam'] ?? '');
    $otherExam = normPartnerField($other['exam'] ?? '');
    $sameExam  = $myExam !== '' && $myExam !== 'other' && $myExam === $otherExam;

    $myBranch    = normPartnerField($me['aspirant_branch'] ?? '');
    $otherBranch = normPartnerField($other['aspirant_branch'] ?? '');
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
    } elseif (normPartnerField($me['city'] ?? '') !== '' && normPartnerField($me['city'] ?? '') === normPartnerField($other['city'] ?? '')) {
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

function formatScoredCandidates(array $me, array $candidates, string $uid): array {
    $scored = array_map(function ($c) use ($me, $uid) {
        $eval      = evaluatePartnerMatch($me, $c);
        $status    = $c['match_status'] ?? null;
        $initiator = $c['match_initiator'] ?? null;
        $direction = $status ? ($initiator === $uid ? 'outgoing' : 'incoming') : null;
        $c['is_public'] = (bool) ($c['is_public'] ?? 1);
        $c['is_pro']    = (bool) ($c['is_pro'] ?? 0);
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
        if ($inA !== $inB) return $inB <=> $inA;

        $fieldCmp = ((int) $b['same_field']) <=> ((int) $a['same_field']);
        if ($fieldCmp !== 0) return $fieldCmp;

        // Pro members get priority placement in partner lists.
        $proCmp = ((int) $b['user']['is_pro']) <=> ((int) $a['user']['is_pro']);
        if ($proCmp !== 0) return $proCmp;

        $scoreCmp = $b['score'] <=> $a['score'];
        if ($scoreCmp !== 0) return $scoreCmp;

        return strcmp((string) ($b['user']['last_active'] ?? ''), (string) ($a['user']['last_active'] ?? ''));
    });

    return $scored;
}
