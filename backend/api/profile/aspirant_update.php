<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true) ?? [];

$subjects = function ($v): string {
    $list = is_array($v) ? $v : [];
    $list = array_values(array_unique(array_filter(array_map(
        fn($s) => mb_substr(trim((string) $s), 0, 60),
        $list
    ))));
    return json_encode(array_slice($list, 0, 15), JSON_UNESCAPED_UNICODE);
};

$stages    = ['starting', 'learning', 'revising', 'mock_tests'];
$languages = ['english', 'hinglish', 'hindi'];

$row = [
    'branch'          => mb_substr(trim((string) ($input['branch'] ?? '')), 0, 100),
    'attempt'         => max(1, min(10, (int) ($input['attempt'] ?? 1))),
    'daily_hours'     => max(0.5, min(16, (float) ($input['daily_hours'] ?? 4))),
    'prep_stage'      => in_array($input['prep_stage'] ?? '', $stages, true) ? $input['prep_stage'] : 'learning',
    'strong_subjects' => $subjects($input['strong_subjects'] ?? []),
    'weak_subjects'   => $subjects($input['weak_subjects'] ?? []),
    'goal'            => mb_substr(trim((string) ($input['goal'] ?? '')), 0, 200),
    'language'        => in_array($input['language'] ?? '', $languages, true) ? $input['language'] : 'english',
];

$cols = array_keys($row);
$sql  = 'INSERT INTO aspirant_profiles (user_id, ' . implode(', ', $cols) . ')
         VALUES (?' . str_repeat(', ?', count($cols)) . ')
         ON DUPLICATE KEY UPDATE ' . implode(', ', array_map(fn($c) => "$c = VALUES($c)", $cols));

getDB()->prepare($sql)->execute(array_merge([$uid], array_values($row)));

sendSuccess([], 'Aspirant profile saved');
