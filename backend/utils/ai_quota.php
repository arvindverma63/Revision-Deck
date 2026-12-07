<?php
require_once __DIR__ . '/response.php';

const FREE_AI_DAILY_LIMIT = 15;
const FREE_SCHEDULE_LIMIT = 3;

function isUserPro(PDO $db, string $uid): bool {
    try {
        $stmt = $db->prepare('SELECT is_pro FROM users WHERE id = ?');
        $stmt->execute([$uid]);
        return (bool) ($stmt->fetchColumn() ?: false);
    } catch (PDOException $e) {
        return false;
    }
}

function getAiQuotaStatus(PDO $db, string $uid): array {
    $isPro = isUserPro($db, $uid);
    $row   = ['chat_used' => 0, 'deck_used' => 0, 'quiz_used' => 0, 'total_used' => 0];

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

    $limit     = $isPro ? null : FREE_AI_DAILY_LIMIT;
    $used      = $row['total_used'];
    $remaining = $isPro ? null : max(0, FREE_AI_DAILY_LIMIT - $used);
    $resetsAt  = gmdate('Y-m-d\T00:00:00\Z', strtotime('tomorrow UTC'));

    return [
        'is_pro'     => $isPro,
        'used'       => $used,
        'limit'      => $limit,
        'remaining'  => $remaining,
        'chat_used'  => $row['chat_used'],
        'deck_used'  => $row['deck_used'],
        'quiz_used'  => $row['quiz_used'],
        'resets_at'  => $resetsAt,
    ];
}

function assertAiQuota(PDO $db, string $uid): array {
    $quota = getAiQuotaStatus($db, $uid);
    if (!$quota['is_pro'] && $quota['remaining'] <= 0) {
        sendError(
            'Daily free AI limit reached (' . FREE_AI_DAILY_LIMIT . '/' . FREE_AI_DAILY_LIMIT . ' used today). Come back tomorrow!',
            429
        );
    }
    return $quota;
}

/**
 * Records 1 AI generation credit under 'chat' | 'deck' | 'quiz' and returns updated quota status.
 */
function recordAiUsage(PDO $db, string $uid, string $kind): array {
    $col = match ($kind) {
        'deck'  => 'deck_used',
        'quiz'  => 'quiz_used',
        default => 'chat_used',
    };
    try {
        $db->prepare(
            "INSERT INTO ai_usage_daily (user_id, usage_date, $col, total_used)
             VALUES (?, UTC_DATE(), 1, 1)
             ON DUPLICATE KEY UPDATE
               $col = $col + 1,
               total_used = total_used + 1"
        )->execute([$uid]);
    } catch (PDOException $e) {
        // Best-effort tracking if migration hasn't run yet.
    }
    return getAiQuotaStatus($db, $uid);
}
