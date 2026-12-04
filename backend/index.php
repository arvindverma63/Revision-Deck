<?php
require_once 'config/env.php';
require_once 'utils/response.php';

loadEnv(__DIR__ . '/.env');

header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

$uri    = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
// Strip deployment prefix:
//   /backend            → production (revision.fakepicker.com/backend/...)
//   /revisiondeck-backend → XAMPP local
$uri    = preg_replace('#^/(backend|revisiondeck-backend)#', '', $uri);
$method = $_SERVER['REQUEST_METHOD'];

match (true) {
    $uri === '/api/auth/verify'                && $method === 'POST' => require 'api/auth/verify.php',
    $uri === '/api/users/update'               && $method === 'POST' => require 'api/users/update.php',
    $uri === '/api/decks/create'               && $method === 'POST' => require 'api/decks/create.php',
    $uri === '/api/decks/list'                 && $method === 'GET'  => require 'api/decks/list.php',
    $uri === '/api/decks/delete'               && $method === 'POST' => require 'api/decks/delete.php',
    $uri === '/api/cards/create'               && $method === 'POST' => require 'api/cards/create.php',
    $uri === '/api/cards/list'                 && $method === 'GET'  => require 'api/cards/list.php',
    $uri === '/api/match/suggest'              && $method === 'GET'  => require 'api/match/suggest.php',
    $uri === '/api/match/request'              && $method === 'POST' => require 'api/match/request.php',
    $uri === '/api/groups/create'              && $method === 'POST' => require 'api/groups/create.php',
    $uri === '/api/groups/list'                && $method === 'GET'  => require 'api/groups/list.php',
    $uri === '/api/groups/join'                && $method === 'POST' => require 'api/groups/join.php',
    $uri === '/api/groups/checkin'             && $method === 'POST' => require 'api/groups/checkin.php',
    $uri === '/api/ai/generate-flashcards'     && $method === 'POST' => require 'api/ai/generate_flashcards.php',
    $uri === '/api/ai/solve-doubt'             && $method === 'POST' => require 'api/ai/solve_doubt.php',
    $uri === '/health'                                                => sendSuccess([], 'Server is running'),
    $uri === '/debug-diag'                                           => (function() {
        $out = [
            'php'               => PHP_VERSION,
            'sapi'              => PHP_SAPI,
            'has_getallheaders' => function_exists('getallheaders'),
            'has_openssl_verify'=> function_exists('openssl_verify'),
            'has_curl'          => function_exists('curl_init'),
            'db_host_set'       => !empty($_ENV['DB_HOST']),
            'db_name_set'       => !empty($_ENV['DB_NAME']),
            'db_pass_set'       => !empty($_ENV['DB_PASS']),
            'gemini_set'        => !empty($_ENV['GEMINI_API_KEY']),
            'groq_set'          => !empty($_ENV['GROQ_API_KEY']),
        ];
        $lp = __DIR__ . '/api/decks/list.php';
        $out['list_php_head'] = file_exists($lp)
            ? substr(file_get_contents($lp), 0, 160) : 'MISSING';
        try {
            $pdo = new PDO(
                "mysql:host={$_ENV['DB_HOST']};dbname={$_ENV['DB_NAME']};charset=utf8mb4",
                $_ENV['DB_USER'], $_ENV['DB_PASS'],
                [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC]
            );
            $out['db_connect'] = 'ok';
            $out['tables']     = $pdo->query('SHOW TABLES')->fetchAll(PDO::FETCH_COLUMN);
            $out['test_user']  = $pdo->query("SELECT id,name FROM users WHERE id='test_user_rd_2026'")->fetch() ?: 'MISSING';
        } catch (Throwable $e) {
            $out['db_error'] = $e->getMessage();
        }
        try {
            require_once __DIR__ . '/middleware/auth.php';
            $out['auth_require'] = 'ok';
        } catch (Throwable $e) {
            $out['auth_error'] = $e->getMessage();
        }
        echo json_encode($out, JSON_PRETTY_PRINT);
        exit;
    })(),
    default                                                          => sendError('Route not found', 404),
};
