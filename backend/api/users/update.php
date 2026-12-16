<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);
if (!is_array($input)) {
    sendError('Invalid JSON payload');
}

$allowed = ['name', 'exam', 'target_year', 'city', 'area', 'lat', 'lng',
            'level', 'study_time', 'study_style', 'is_public', 'show_last_seen'];

$fields = [];
$values = [];

foreach ($allowed as $field) {
    if (array_key_exists($field, $input)) {
        $val = $input[$field];
        if ($field === 'is_public' || $field === 'show_last_seen') {
            $val = ($val === true || $val === 1 || $val === '1' || $val === 'true') ? 1 : 0;
        }
        $fields[] = "$field = ?";
        $values[] = $val;
    }
}

if (empty($fields)) {
    sendError('No valid fields provided');
}

$values[] = $uid;
$db = getDB();
$db->prepare('UPDATE users SET ' . implode(', ', $fields) . ' WHERE id = ?')
   ->execute($values);

sendSuccess([], 'Profile updated');
