<?php
// Server, database and configuration health for the admin panel. Never returns secret values.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

$set = fn(string $k) => trim((string) ($_ENV[$k] ?? '')) !== '';
$config = [
    ['key' => 'GROQ_API_KEY',                 'label' => 'Groq AI (tutor, decks, quizzes)', 'ok' => $set('GROQ_API_KEY'),                 'required' => true],
    ['key' => 'GEMINI_API_KEY',               'label' => 'Gemini AI (fallback)',            'ok' => $set('GEMINI_API_KEY'),               'required' => false],
    ['key' => 'FIREBASE_PROJECT_ID',          'label' => 'Firebase sign-in',                'ok' => $set('FIREBASE_PROJECT_ID'),          'required' => true],
    ['key' => 'FIREBASE_SERVICE_ACCOUNT_B64', 'label' => 'Push notifications (FCM)',        'ok' => $set('FIREBASE_SERVICE_ACCOUNT_B64'), 'required' => false],
    ['key' => 'IMGBB_API_KEY',                'label' => 'Image hosting (ImgBB)',           'ok' => $set('IMGBB_API_KEY'),                'required' => false],
    ['key' => 'RAZORPAY_KEY_ID',              'label' => 'Razorpay key id',                 'ok' => $set('RAZORPAY_KEY_ID'),              'required' => true],
    ['key' => 'RAZORPAY_KEY_SECRET',          'label' => 'Razorpay key secret',             'ok' => $set('RAZORPAY_KEY_SECRET'),          'required' => true],
    ['key' => 'JWT_SECRET',                   'label' => 'Signing secret',                  'ok' => $set('JWT_SECRET'),                   'required' => true],
    ['key' => 'ADMIN_PASSWORD',               'label' => 'Admin password',                  'ok' => $set('ADMIN_PASSWORD'),               'required' => true],
];
$razorKey = (string) ($_ENV['RAZORPAY_KEY_ID'] ?? '');

$tables = adminRows($db,
    'SELECT table_name AS name, table_rows AS approx_rows,
            ROUND((data_length + index_length) / 1024) AS size_kb
     FROM information_schema.tables WHERE table_schema = DATABASE() ORDER BY (data_length + index_length) DESC');

$migrations = array_map('basename', glob(__DIR__ . '/../../migrations/*.sql') ?: []);

$uploads = __DIR__ . '/../../uploads';
$uploadFiles = 0; $uploadBytes = 0;
if (is_dir($uploads)) {
    foreach (new RecursiveIteratorIterator(new RecursiveDirectoryIterator($uploads, FilesystemIterator::SKIP_DOTS)) as $f) {
        if ($f->isFile() && $f->getFilename() !== '.htaccess') { $uploadFiles++; $uploadBytes += $f->getSize(); }
    }
}

sendSuccess([
    'server' => [
        'php'         => PHP_VERSION,
        'mysql'       => (string) adminScalar($db, 'SELECT VERSION()', [], ''),
        'server_time' => gmdate('c'),
        'db_time'     => (string) adminScalar($db, 'SELECT NOW()', [], ''),
        'timezone'    => date_default_timezone_get(),
        'software'    => $_SERVER['SERVER_SOFTWARE'] ?? '',
    ],
    'config'      => $config,
    'razorpay_mode' => $razorKey === '' ? 'not set' : (str_starts_with($razorKey, 'rzp_live_') ? 'live' : 'test'),
    'warnings'    => array_values(array_filter([
        'The test-login token (RD_TEST_BYPASS_2026) is still accepted by the API. Remove it before public launch.',
        $set('GEMINI_API_KEY') ? null : 'Gemini key missing: AI falls back to Groq only.',
        $set('FIREBASE_SERVICE_ACCOUNT_B64') ? null : 'FCM service account missing: chat uses polling instead of instant push.',
    ])),
    'tables'      => $tables,
    'migrations'  => $migrations,
    'uploads'     => ['files' => $uploadFiles, 'size_kb' => (int) round($uploadBytes / 1024)],
]);
