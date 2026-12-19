<?php
/**
 * Daily AI budget guard: adds up today's estimated AI cost from ai_calls (tokens x paid list prices) and, once the
 * day's budget is used, pauses AI for Free users until midnight UTC. Pro users are never paused.
 * The budget (in rupees per day) is set in Admin → AI usage; 0 turns the guard off.
 */

/** Paid list prices in USD per million tokens [input, output]. Estimates only: check the providers' pricing pages. */
const AI_PRICES = [
    'openai/gpt-oss-120b' => [0.15, 0.60],
    'openai/gpt-oss-20b'  => [0.075, 0.30],
];
const AI_USD_INR = 88;
const AI_DEFAULT_DAILY_BUDGET_INR = 30;

function appSetting(PDO $db, string $key, ?string $default = null): ?string {
    try {
        $st = $db->prepare('SELECT v FROM app_settings WHERE k = ?');
        $st->execute([$key]);
        $v = $st->fetchColumn();
        return $v === false ? $default : (string) $v;
    } catch (Throwable $e) {
        return $default; // table not migrated yet
    }
}

function setAppSetting(PDO $db, string $key, string $value): void {
    $db->prepare('INSERT INTO app_settings (k, v, updated_at) VALUES (?, ?, UTC_TIMESTAMP())
                  ON DUPLICATE KEY UPDATE v = VALUES(v), updated_at = VALUES(updated_at)')->execute([$key, $value]);
}

/** SQL expression for the estimated USD cost of ai_calls rows (models without a price count as free). */
function aiCostSql(): string {
    $cases = [];
    foreach (AI_PRICES as $model => [$in, $out]) {
        $cases[] = sprintf("WHEN '%s' THEN (prompt_tokens * %F + completion_tokens * %F) / 1000000", addslashes($model), $in, $out);
    }
    return 'CASE model ' . implode(' ', $cases) . ' ELSE 0 END';
}

/** Estimated AI spend in rupees since $sinceSql (an SQL expression, default today UTC). */
function aiSpendInr(PDO $db, string $sinceSql = 'UTC_DATE()'): float {
    try {
        $usd = (float) $db->query('SELECT COALESCE(SUM(' . aiCostSql() . "), 0) FROM ai_calls WHERE created_at >= $sinceSql")->fetchColumn();
    } catch (Throwable $e) {
        return 0.0;
    }
    return $usd * AI_USD_INR;
}

function aiDailyBudgetInr(PDO $db): float {
    $v = appSetting($db, 'ai_daily_budget_inr');
    if ($v === null) $v = (string) ($_ENV['AI_DAILY_BUDGET_INR'] ?? AI_DEFAULT_DAILY_BUDGET_INR);
    return max(0.0, (float) $v);
}

/** {budget_inr, spent_inr, free_paused}. A budget of 0 means no limit. */
function aiBudgetStatus(PDO $db): array {
    static $cache = null; // one lookup per request
    if ($cache !== null) return $cache;
    $budget = aiDailyBudgetInr($db);
    $spent  = aiSpendInr($db);
    return $cache = [
        'budget_inr'  => round($budget, 2),
        'spent_inr'   => round($spent, 2),
        'free_paused' => $budget > 0 && $spent >= $budget,
        'resets_at'   => gmdate('Y-m-d\T00:00:00\Z', strtotime('tomorrow UTC')),
    ];
}
