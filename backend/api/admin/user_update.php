<?php
// Admin actions on a user: grant or extend Monthly Standard, or revoke it.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$db = getDB();

$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$id     = trim((string) ($input['id'] ?? ''));
$action = (string) ($input['action'] ?? '');
if ($id === '') sendError('id is required');

$exists = (int) adminScalar($db, 'SELECT COUNT(*) FROM users WHERE id = ?', [$id]);
if (!$exists) sendError('User not found', 404);

switch ($action) {
    case 'grant_pro':
        $days = (int) ($input['days'] ?? 30);
        if ($days < 1 || $days > 366) sendError('days must be 1–366');
        // Extend from the current expiry if it's still in the future.
        $db->prepare(
            'UPDATE users SET is_pro = 1,
                pro_expires_at = DATE_ADD(GREATEST(COALESCE(pro_expires_at, UTC_TIMESTAMP()), UTC_TIMESTAMP()), INTERVAL ? DAY)
             WHERE id = ?'
        )->execute([$days, $id]);
        break;
    case 'revoke_pro':
        $db->prepare('UPDATE users SET is_pro = 0, pro_expires_at = NULL WHERE id = ?')->execute([$id]);
        break;
    default:
        sendError('Unknown action');
}

$row = adminRows($db, 'SELECT is_pro, pro_expires_at FROM users WHERE id = ?', [$id])[0] ?? [];
sendSuccess($row, 'Updated');
