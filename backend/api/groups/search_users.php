<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid     = authenticate();
$groupId = (int) ($_GET['group_id'] ?? 0);
$query   = trim((string) ($_GET['q'] ?? ''));

if ($groupId <= 0) {
    sendError('group_id is required');
}

$db = getDB();
assertGroupCreator($db, $groupId, $uid);

$params = [$groupId];
$where  = "u.id NOT IN (SELECT user_id FROM group_members WHERE group_id = ?) AND (u.name IS NOT NULL AND u.name != '')";
if ($query !== '') {
    $like = '%' . $query . '%';
    $where .= ' AND (u.name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?)';
    $params[] = $like;
    $params[] = $like;
    $params[] = $like;
}

$stmt = $db->prepare(
    "SELECT u.id, u.name, u.avatar_url, u.exam, u.target_year, u.city, u.level, u.streak
     FROM users u
     WHERE $where
     ORDER BY u.last_active DESC
     LIMIT 25"
);
$stmt->execute($params);

$users = array_map(fn($u) => [
    'id'          => $u['id'],
    'name'        => $u['name'] ?: 'Student',
    'avatar_url'  => $u['avatar_url'] ?: null,
    'exam'        => $u['exam'] ?? '',
    'target_year' => $u['target_year'] !== null ? (int) $u['target_year'] : null,
    'city'        => $u['city'] ?: null,
    'level'       => $u['level'] ?? 'beginner',
    'streak'      => (int) ($u['streak'] ?? 0),
], $stmt->fetchAll());

sendSuccess($users);
