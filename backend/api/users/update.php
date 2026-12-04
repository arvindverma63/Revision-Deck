<?php
require_once '../../config/database.php';
require_once '../../middleware/auth.php';
require_once '../../utils/response.php';

$uid   = authenticate();
$input = json_decode(file_get_contents('php://input'), true);

$allowed = ['name', 'exam', 'target_year', 'city', 'area', 'lat', 'lng',
            'level', 'study_time', 'study_style'];

$fields = [];
$values = [];

foreach ($allowed as $field) {
    if (array_key_exists($field, $input)) {
        $fields[] = "$field = ?";
        $values[] = $input[$field];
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
