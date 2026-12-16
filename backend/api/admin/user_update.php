<?php
// Admin actions on a user: grant/extend or revoke Monthly Standard; block or unblock the account.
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
    case 'block':
        // The account can't use the app any more and disappears from search, stories and the feed.
        $reason = mb_substr(trim((string) ($input['reason'] ?? '')), 0, 255, 'UTF-8');
        $db->prepare('UPDATE users SET blocked_at = UTC_TIMESTAMP(), blocked_reason = ? WHERE id = ?')
           ->execute([$reason !== '' ? $reason : null, $id]);
        // Stop push notifications to the blocked phone.
        $db->prepare('UPDATE users SET fcm_token = NULL WHERE id = ?')->execute([$id]);
        break;
    case 'unblock':
        $db->prepare('UPDATE users SET blocked_at = NULL, blocked_reason = NULL WHERE id = ?')->execute([$id]);
        break;
    default:
        sendError('Unknown action');
}

$row = adminRows($db, 'SELECT is_pro, pro_expires_at, blocked_at, blocked_reason FROM users WHERE id = ?', [$id])[0] ?? [];
sendSuccess($row, 'Updated');
