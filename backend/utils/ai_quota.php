<?php
require_once __DIR__ . '/response.php';

const AI_LIMITS = [
    'free' => [
        'chat'      => 10,
        'deck'      => 5,
        'quiz'      => 5,
        'schedules' => 3,
    ],
    'standard' => [
        'chat'      => 50,
        'deck'      => 30,
        'quiz'      => 30,
        'schedules' => 10,
    ],
];

function getUserPlanInfo(PDO $db, string $uid): array {
    try {
        $stmt = $db->prepare('SELECT is_pro, pro_expires_at FROM users WHERE id = ?');
        $stmt->execute([$uid]);
        $row = $stmt->fetch();
        if ($row && (bool) ($row['is_pro'] ?? false)) {
            $exp = $row['pro_expires_at'] ?? null;
            if ($exp === null || $exp === '' || strtotime($exp . ' UTC') > time()) {
                return [
                    'is_pro'         => true,
                    'plan'           => 'standard',
                    'plan_name'      => 'Monthly Standard',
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
        'plan_name'      => 'Free',
        'pro_expires_at' => null,
    ];
}

function isUserPro(PDO $db, string $uid): bool {
    return getUserPlanInfo($db, $uid)['is_pro'];
}

function getAiQuotaStatus(PDO $db, string $uid): array {
    $planInfo = getUserPlanInfo($db, $uid);
    $limits   = AI_LIMITS[$planInfo['plan']];
    $row      = ['chat_used' => 0, 'deck_used' => 0, 'quiz_used' => 0, 'total_used' => 0];

    try {
        $stmt = $db->prepare(
            'SELECT chat_used, deck_used, quiz_used, total_used
             FROM ai_usage_daily
             WHERE user_id = ? AND usage_date = UTC_DATE()'
        );
        $stmt->execute([$uid]);
        $fetched = $stmt->fetch();
        if ($fetched) {
            $row = [
                'chat_used'  => (int) $fetched['chat_used'],
                'deck_used'  => (int) $fetched['deck_used'],
                'quiz_used'  => (int) $fetched['quiz_used'],
                'total_used' => (int) $fetched['total_used'],
            ];
        }
    } catch (PDOException $e) {
        // Table not migrated yet.
    }

    $chatRem = max(0, $limits['chat'] - $row['chat_used']);
    $deckRem = max(0, $limits['deck'] - $row['deck_used']);
    $quizRem = max(0, $limits['quiz'] - $row['quiz_used']);
    $totalLimit = $limits['chat'] + $limits['deck'] + $limits['quiz'];
    $totalUsed  = $row['chat_used'] + $row['deck_used'] + $row['quiz_used'];
    $totalRem   = max(0, $totalLimit - $totalUsed);

    return [
        'is_pro'         => $planInfo['is_pro'],
        'plan'           => $planInfo['plan'],
        'plan_name'      => $planInfo['plan_name'],
        'pro_expires_at' => $planInfo['pro_expires_at'],
        'used'           => $totalUsed,
        'limit'          => $totalLimit,
        'remaining'      => $totalRem,
        'chat_used'      => $row['chat_used'],
        'chat_limit'     => $limits['chat'],
        'chat_remaining' => $chatRem,
        'deck_used'      => $row['deck_used'],
        'deck_limit'     => $limits['deck'],
        'deck_remaining' => $deckRem,
        'quiz_used'      => $row['quiz_used'],
        'quiz_limit'     => $limits['quiz'],
        'quiz_remaining' => $quizRem,
        'resets_at'      => gmdate('Y-m-d\T00:00:00\Z', strtotime('tomorrow UTC')),
    ];
}

function assertAiQuota(PDO $db, string $uid, string $kind = 'chat', int $units = 1): array {
    $quota = getAiQuotaStatus($db, $uid);
    $units = max(1, $units);

    $remKey   = "{$kind}_remaining";
    $limitKey = "{$kind}_limit";
    $rem      = (int) ($quota[$remKey] ?? 0);
    $limit    = (int) ($quota[$limitKey] ?? 0);

    if ($rem < $units) {
        $label = match ($kind) {
            'deck'  => 'flashcard/deck',
            'quiz'  => 'quiz',
            default => 'AI chat',
        };
        $planLabel = $quota['is_pro'] ? 'Monthly Standard' : 'Free tier';
        $upgradeHint = $quota['is_pro']
            ? 'Resets daily at midnight UTC.'
            : 'Upgrade to Monthly Standard (30 quiz, 30 cards, 50 chats/day) or try again tomorrow.';
        if ($rem > 0 && $units > 1) {
            sendError("Only $rem $label generation(s) left today ($limit/day on $planLabel). $upgradeHint", 429);
        }
        sendError("Daily $label limit reached ($limit/$limit on $planLabel). $upgradeHint", 429);
    }

    return $quota;
}

/**
 * Records [units] AI usage credits under 'chat' | 'deck' | 'quiz' and returns updated quota status.
 */
function recordAiUsage(PDO $db, string $uid, string $kind, int $units = 1): array {
    $units = max(1, $units);
    $col = match ($kind) {
        'deck'  => 'deck_used',
        'quiz'  => 'quiz_used',
        default => 'chat_used',
    };
    try {
        $db->prepare(
            "INSERT INTO ai_usage_daily (user_id, usage_date, $col, total_used)
             VALUES (?, UTC_DATE(), ?, ?)
             ON DUPLICATE KEY UPDATE
               $col = $col + ?,
               total_used = total_used + ?"
        )->execute([$uid, $units, $units, $units, $units]);
    } catch (PDOException $e) {
        // Best-effort tracking if migration hasn't run yet.
    }
    return getAiQuotaStatus($db, $uid);
}
