<?php
require_once __DIR__ . '/response.php';
require_once __DIR__ . '/ai_budget.php';

/**
 * Daily allowances per plan. 'mock' on Free is per 7 days (see mockUsage()); everything else resets daily at 00:00 UTC.
 * notes = photo/PDF notes → flashcards, photo = photo doubts in the AI Tutor.
 */
const AI_LIMITS = [
    'free' => [
        'chat'      => 10,
        'deck'      => 5,
        'quiz'      => 5,
        'schedules' => 3,
        'notes'     => 1,
        'photo'     => 2,
        'mock'      => 1,   // per week
    ],
    'standard' => [
        'chat'      => 50,
        'deck'      => 30,
        'quiz'      => 30,
        'schedules' => 10,
        'notes'     => 10,
        'photo'     => 15,
        'mock'      => 5,   // per day
    ],
];

/** Other Pro limits that aren't daily AI credits. */
const FREE_MOCK_MAX_QUESTIONS = 10;
const PRO_MOCK_MAX_QUESTIONS  = 100;
const PRO_BOOSTS_PER_30_DAYS  = 3;
const FREE_GROUP_MAX_MEMBERS  = 15;
const PRO_GROUP_MAX_MEMBERS   = 50;
const PRO_PRICE_LABEL         = '₹50/month or ₹399/year';

/** SQL that is true when the user row (alias) has an active Pro plan. */
function proActiveSql(string $alias = 'u'): string {
    return "($alias.is_pro = 1 AND ($alias.pro_expires_at IS NULL OR $alias.pro_expires_at > UTC_TIMESTAMP()))";
}

function getUserPlanInfo(PDO $db, string $uid): array {
    // Deploy checks: the test-bypass account (only) can act as Pro with "X-Test-Pro: 1". Real users are unaffected.
    if (defined('TEST_UID') && $uid === TEST_UID && ($_SERVER['HTTP_X_TEST_PRO'] ?? '') === '1') {
        return ['is_pro' => true, 'plan' => 'standard', 'billing' => 'monthly', 'plan_name' => 'Monthly Standard', 'pro_expires_at' => null];
    }
    try {
        try {
            $stmt = $db->prepare('SELECT is_pro, pro_expires_at, pro_plan FROM users WHERE id = ?');
            $stmt->execute([$uid]);
        } catch (PDOException $e) {
            $stmt = $db->prepare('SELECT is_pro, pro_expires_at, NULL AS pro_plan FROM users WHERE id = ?');
            $stmt->execute([$uid]);
        }
        $row = $stmt->fetch();
        if ($row && (bool) ($row['is_pro'] ?? false)) {
            $exp = $row['pro_expires_at'] ?? null;
            if ($exp === null || $exp === '' || strtotime($exp . ' UTC') > time()) {
                $yearly = ($row['pro_plan'] ?? '') === 'yearly';
                return [
                    'is_pro'         => true,
                    'plan'           => 'standard',
                    'billing'        => $yearly ? 'yearly' : 'monthly',
                    'plan_name'      => $yearly ? 'Yearly Pro' : 'Monthly Standard',
                    'pro_expires_at' => $exp ? str_replace(' ', 'T', $exp) . 'Z' : null,
                ];
            }
        }
    } catch (PDOException $e) {
        // Fallback when migration hasn't run yet.
    }

    return [
        'is_pro'         => false,
        'plan'           => 'free',
        'billing'        => null,
        'plan_name'      => 'Free',
        'pro_expires_at' => null,
    ];
}

function isUserPro(PDO $db, string $uid): bool {
    return getUserPlanInfo($db, $uid)['is_pro'];
}

/**
 * Stops the request with HTTP 402 when the user isn't Pro. The app shows the upgrade sheet on 402.
 */
function requirePro(PDO $db, string $uid, string $feature): void {
    if (!isUserPro($db, $uid)) {
        sendError("$feature is part of RevisionDeck Pro (" . PRO_PRICE_LABEL . ').', 402);
    }
}

/** Mock tests used in the current window: last 7 days on Free, today on Pro. */
function mockUsage(PDO $db, string $uid, bool $pro): int {
    try {
        $sql = $pro
            ? 'SELECT COUNT(*) FROM mock_tests WHERE user_id = ? AND retake_of IS NULL AND created_at >= UTC_DATE()'
            : 'SELECT COUNT(*) FROM mock_tests WHERE user_id = ? AND retake_of IS NULL AND created_at > UTC_TIMESTAMP() - INTERVAL 7 DAY';
        $st = $db->prepare($sql);
        $st->execute([$uid]);
        return (int) $st->fetchColumn();
    } catch (PDOException $e) {
        return 0;
    }
}

function getAiQuotaStatus(PDO $db, string $uid): array {
    $planInfo = getUserPlanInfo($db, $uid);
    $limits   = AI_LIMITS[$planInfo['plan']];
    $row      = ['chat_used' => 0, 'deck_used' => 0, 'quiz_used' => 0, 'notes_used' => 0, 'photo_used' => 0];

    try {
        try {
            $stmt = $db->prepare(
                'SELECT chat_used, deck_used, quiz_used, notes_used, photo_used
                 FROM ai_usage_daily WHERE user_id = ? AND usage_date = UTC_DATE()'
            );
            $stmt->execute([$uid]);
        } catch (PDOException $e) {
            $stmt = $db->prepare(
                'SELECT chat_used, deck_used, quiz_used, 0 AS notes_used, 0 AS photo_used
                 FROM ai_usage_daily WHERE user_id = ? AND usage_date = UTC_DATE()'
            );
            $stmt->execute([$uid]);
        }
        $fetched = $stmt->fetch();
        if ($fetched) {
            foreach ($row as $k => $_) $row[$k] = (int) $fetched[$k];
        }
    } catch (PDOException $e) {
        // Table not migrated yet.
    }
    $mockUsed = mockUsage($db, $uid, $planInfo['is_pro']);

    $chatRem = max(0, $limits['chat'] - $row['chat_used']);
    $deckRem = max(0, $limits['deck'] - $row['deck_used']);
    $quizRem = max(0, $limits['quiz'] - $row['quiz_used']);
    $totalLimit = $limits['chat'] + $limits['deck'] + $limits['quiz'];
    $totalUsed  = $row['chat_used'] + $row['deck_used'] + $row['quiz_used'];
    $totalRem   = max(0, $totalLimit - $totalUsed);

    return [
        'is_pro'          => $planInfo['is_pro'],
        'plan'            => $planInfo['plan'],
        'billing'         => $planInfo['billing'],
        'plan_name'       => $planInfo['plan_name'],
        'pro_expires_at'  => $planInfo['pro_expires_at'],
        'used'            => $totalUsed,
        'limit'           => $totalLimit,
        'remaining'       => $totalRem,
        'chat_used'       => $row['chat_used'],
        'chat_limit'      => $limits['chat'],
        'chat_remaining'  => $chatRem,
        'deck_used'       => $row['deck_used'],
        'deck_limit'      => $limits['deck'],
        'deck_remaining'  => $deckRem,
        'quiz_used'       => $row['quiz_used'],
        'quiz_limit'      => $limits['quiz'],
        'quiz_remaining'  => $quizRem,
        'notes_used'      => $row['notes_used'],
        'notes_limit'     => $limits['notes'],
        'notes_remaining' => max(0, $limits['notes'] - $row['notes_used']),
        'photo_used'      => $row['photo_used'],
        'photo_limit'     => $limits['photo'],
        'photo_remaining' => max(0, $limits['photo'] - $row['photo_used']),
        'mock_used'       => $mockUsed,
        'mock_limit'      => $limits['mock'],
        'mock_remaining'  => max(0, $limits['mock'] - $mockUsed),
        'mock_period'     => $planInfo['is_pro'] ? 'day' : 'week',
        'mock_max_questions' => $planInfo['is_pro'] ? PRO_MOCK_MAX_QUESTIONS : FREE_MOCK_MAX_QUESTIONS,
        'resets_at'       => gmdate('Y-m-d\T00:00:00\Z', strtotime('tomorrow UTC')),
    ];
}

function aiKindLabel(string $kind): string {
    return match ($kind) {
        'deck'  => 'flashcard/deck',
        'quiz'  => 'quiz',
        'notes' => 'notes-to-flashcards',
        'photo' => 'photo doubt',
        'mock'  => 'mock test',
        default => 'AI chat',
    };
}

function assertAiQuota(PDO $db, string $uid, string $kind = 'chat', int $units = 1): array {
    $quota = getAiQuotaStatus($db, $uid);
    $units = max(1, $units);
    // Free users get the cheaper models (see groqDeep), and pause when today's AI budget is used up.
    $GLOBALS['AI_USER_PRO'] = (bool) $quota['is_pro'];
    if (!$quota['is_pro'] && aiBudgetStatus($db)['free_paused']) {
        sendError('Free AI is resting for today because of high demand. It comes back at midnight UTC (5:30 AM IST), '
            . 'or upgrade to Pro (' . PRO_PRICE_LABEL . ') to keep using it now.', 429);
    }

    $rem   = (int) ($quota["{$kind}_remaining"] ?? 0);
    $limit = (int) ($quota["{$kind}_limit"] ?? 0);

    if ($rem < $units) {
        $label  = aiKindLabel($kind);
        $period = $kind === 'mock' ? ($quota['mock_period'] === 'week' ? 'week' : 'day') : 'day';
        $planLabel = $quota['is_pro'] ? $quota['plan_name'] : 'Free tier';
        $upgradeHint = $quota['is_pro']
            ? ($period === 'week' ? 'Try again later this week.' : 'Resets daily at midnight UTC.')
            : 'Upgrade to Pro (' . PRO_PRICE_LABEL . ') for much higher limits, or try again ' . ($period === 'week' ? 'next week.' : 'tomorrow.');
        if ($rem > 0 && $units > 1) {
            sendError("Only $rem $label credit(s) left ($limit per $period on $planLabel). $upgradeHint", 429);
        }
        sendError(ucfirst($label) . " limit reached ($limit per $period on $planLabel). " . $upgradeHint, 429);
    }

    return $quota;
}

/**
 * Records [units] usage under 'chat' | 'deck' | 'quiz' | 'notes' | 'photo' and returns updated quota status.
 * Mock tests are counted from mock_tests rows, so 'mock' needs no record here.
 */
function recordAiUsage(PDO $db, string $uid, string $kind, int $units = 1): array {
    $units = max(1, $units);
    $col = match ($kind) {
        'deck'  => 'deck_used',
        'quiz'  => 'quiz_used',
        'notes' => 'notes_used',
        'photo' => 'photo_used',
        default => 'chat_used',
    };
    // Only chat/deck/quiz count toward the legacy combined total.
    $total = in_array($kind, ['chat', 'deck', 'quiz'], true) ? $units : 0;
    try {
        $db->prepare(
            "INSERT INTO ai_usage_daily (user_id, usage_date, $col, total_used)
             VALUES (?, UTC_DATE(), ?, ?)
             ON DUPLICATE KEY UPDATE
               $col = $col + ?,
               total_used = total_used + ?"
        )->execute([$uid, $units, $total, $units, $total]);
    } catch (PDOException $e) {
        // Best-effort tracking if migration hasn't run yet.
    }
    return getAiQuotaStatus($db, $uid);
}
