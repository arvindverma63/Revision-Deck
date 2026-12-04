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
    $uri === '/debug-files'                                          => (function() {
        $base = __DIR__;
        $files = [];
        $it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($base, FilesystemIterator::SKIP_DOTS));
        foreach ($it as $f) { $files[] = str_replace($base, '', $f->getPathname()); }
        sort($files);
        echo json_encode(['base' => $base, 'files' => $files]);
        exit;
    })(),
    default                                                          => sendError('Route not found', 404),
};
