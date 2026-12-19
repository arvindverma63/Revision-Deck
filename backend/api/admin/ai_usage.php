<?php
// GET /api/admin/ai-usage?days=1|7|30  — AI provider usage: live Groq limits, calls and tokens by model and feature,
// tokens per day, recent failures and an estimated cost at paid prices.
// POST /api/admin/ai-usage {action: "check"} — refreshes the live Groq limits with one tiny request per model.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai.php';
require_once __DIR__ . '/../../utils/ai_budget.php';

requireAdmin();
$db = getDB();

$groqModels = array_values(array_unique([
    $_ENV['GROQ_DEEP_MODEL'] ?? 'openai/gpt-oss-120b',
    $_ENV['GROQ_MODEL'] ?? 'openai/gpt-oss-20b',
]));

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $in = json_decode(file_get_contents('php://input'), true) ?: [];
    if (($in['action'] ?? '') === 'budget') {
        $inr = (float) ($in['daily_inr'] ?? -1);
        if ($inr < 0 || $inr > 100000) sendError('Enter a daily budget between ₹0 and ₹1,00,000 (0 = no limit)');
        try {
            setAppSetting($db, 'ai_daily_budget_inr', (string) round($inr, 2));
        } catch (Throwable $e) {
            sendError('Settings table is not ready yet. Deploy migrations and try again.', 500);
        }
        sendSuccess(['budget' => aiBudgetStatus($db)]);
    }
    $GLOBALS['AI_FEATURE'] = 'admin/limit-check';
    $checked = [];
    foreach ($groqModels as $m) {
        try {
            groqRequest(['model' => $m, 'messages' => [['role' => 'user', 'content' => 'Reply with OK']], 'max_tokens' => 8,
                         'reasoning_effort' => 'low'], 20);
            $checked[] = $m;
        } catch (RuntimeException $e) {
            // The limits are still saved from the error response headers when Groq sends them.
        }
    }
    sendSuccess(['checked' => $checked]);
}

$days  = in_array((int) ($_GET['days'] ?? 1), [1, 7, 30], true) ? (int) $_GET['days'] : 1;
$since = $days === 1 ? 'UTC_DATE()' : "UTC_TIMESTAMP() - INTERVAL $days DAY";

$limits = adminRows($db, 'SELECT model, provider, limit_requests, remaining_requests, reset_requests, limit_tokens,
                                 remaining_tokens, reset_tokens, updated_at FROM ai_provider_limits ORDER BY model');

$byModel = adminRows($db, "SELECT provider, model, COUNT(*) AS calls, SUM(ok = 0) AS failed,
                                  SUM(prompt_tokens) AS input_tokens, SUM(completion_tokens) AS output_tokens,
                                  SUM(total_tokens) AS tokens, ROUND(AVG(ms)) AS avg_ms
                           FROM ai_calls WHERE created_at >= $since GROUP BY provider, model ORDER BY tokens DESC");

$byFeature = adminRows($db, "SELECT feature, COUNT(*) AS calls, SUM(ok = 0) AS failed, SUM(total_tokens) AS tokens
                             FROM ai_calls WHERE created_at >= $since GROUP BY feature ORDER BY tokens DESC LIMIT 25");

// Calls per model today (UTC), to show beside Groq's daily request limit.
$todayCalls = [];
foreach (adminRows($db, 'SELECT model, COUNT(*) AS c, SUM(total_tokens) AS t FROM ai_calls
                         WHERE created_at >= UTC_DATE() GROUP BY model') as $r) {
    $todayCalls[$r['model']] = ['calls' => (int) $r['c'], 'tokens' => (int) $r['t']];
}

$series = adminRows($db, "SELECT DATE(created_at) AS date, COUNT(*) AS calls, SUM(total_tokens) AS tokens
                          FROM ai_calls WHERE created_at >= UTC_DATE() - INTERVAL 29 DAY GROUP BY DATE(created_at)");
$byDate = array_column($series, null, 'date');
$daily = [];
for ($i = 29; $i >= 0; $i--) {
    $d = gmdate('Y-m-d', strtotime("-$i day"));
    $daily[] = ['date' => $d, 'calls' => (int) ($byDate[$d]['calls'] ?? 0), 'tokens' => (int) ($byDate[$d]['tokens'] ?? 0)];
}

$failures = adminRows($db, 'SELECT created_at, provider, model, feature, error FROM ai_calls
                            WHERE ok = 0 ORDER BY id DESC LIMIT 15');

// Estimated cost for the selected period and for the last 30 days, at paid prices.
$cost = fn(array $rows) => array_sum(array_map(function ($r) {
    $p = AI_PRICES[$r['model']] ?? null;
    return $p ? ($r['input_tokens'] * $p[0] + $r['output_tokens'] * $p[1]) / 1e6 : 0;
}, $rows));
$month = adminRows($db, 'SELECT model, SUM(prompt_tokens) AS input_tokens, SUM(completion_tokens) AS output_tokens
                         FROM ai_calls WHERE created_at >= UTC_TIMESTAMP() - INTERVAL 30 DAY GROUP BY model');

$firstLog = adminScalar($db, 'SELECT MIN(created_at) FROM ai_calls', [], null);

// Pro income vs AI cost over the last 30 days, so the budget can follow income.
$proIncomeInr = (float) adminScalar($db, "SELECT COALESCE(SUM(amount_paise), 0) / 100 FROM payments
                                          WHERE status = 'paid' AND paid_at >= UTC_TIMESTAMP() - INTERVAL 30 DAY", [], 0);
$dailyCost = adminRows($db, 'SELECT DATE(created_at) AS date, SUM(' . aiCostSql() . ') AS usd FROM ai_calls
                             WHERE created_at >= UTC_DATE() - INTERVAL 6 DAY GROUP BY DATE(created_at)');

sendSuccess([
    'days'         => $days,
    'groq_models'  => $groqModels,
    'limits'       => $limits,
    'today'        => $todayCalls,
    'by_model'     => $byModel,
    'by_feature'   => $byFeature,
    'daily'        => $daily,
    'failures'     => $failures,
    'cost_usd'     => ['period' => round($cost($byModel), 4), 'last_30d' => round($cost($month), 4)],
    'prices'       => AI_PRICES,
    'logging_since' => $firstLog,
    'budget'       => aiBudgetStatus($db) + [
        'pro_income_30d_inr' => round($proIncomeInr, 2),
        'ai_cost_30d_inr'    => round($cost($month) * AI_USD_INR, 2),
        'avg_daily_cost_inr' => $dailyCost ? round(array_sum(array_column($dailyCost, 'usd')) / count($dailyCost) * AI_USD_INR, 2) : 0,
        'usd_inr'            => AI_USD_INR,
    ],
    'gemini_configured' => trim((string) ($_ENV['GEMINI_API_KEY'] ?? '')) !== '',
]);
