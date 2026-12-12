<?php
require_once __DIR__ . '/fcm.php';

/**
 * Adds an in-app notification (Notifications screen) and, when FCM is configured,
 * a best-effort push to the user's device. Never throws: a failed notification
 * must not fail the request that caused it.
 *
 * $replace: drop the recipient's earlier notifications of this type from the same actor
 * first, so re-sending a request doesn't stack duplicates.
 */
function notifyUser(PDO $db, string $toUid, string $type, string $title, string $body = '',
                    ?string $actorId = null, bool $replace = false): void {
    try {
        if ($replace && $actorId !== null) {
            $db->prepare('DELETE FROM notifications WHERE user_id = ? AND type = ? AND actor_id = ?')
               ->execute([$toUid, $type, $actorId]);
        }
        $db->prepare('INSERT INTO notifications (user_id, type, title, body, actor_id, created_at)
                      VALUES (?, ?, ?, ?, ?, UTC_TIMESTAMP())')
           ->execute([$toUid, $type, mb_substr($title, 0, 200, 'UTF-8'), mb_substr($body, 0, 500, 'UTF-8'), $actorId]);
    } catch (Throwable $e) {
        error_log('notifyUser insert failed: ' . $e->getMessage());
        return;
    }

    if (!fcmConfigured()) return;
    try {
        $t = $db->prepare('SELECT fcm_token FROM users WHERE id = ?');
        $t->execute([$toUid]);
        $token = trim((string) ($t->fetchColumn() ?: ''));
        if ($token !== '') {
            fcmSendToken($token, ['type' => $type, 'actor_id' => (string) $actorId], ['title' => $title, 'body' => $body]);
        }
    } catch (Throwable $e) {
        error_log('notifyUser push failed: ' . $e->getMessage());
    }
}

/** Once a connect request is answered, its notification no longer needs attention. */
function markConnectRequestRead(PDO $db, string $uid, string $fromUid): void {
    try {
        $db->prepare("UPDATE notifications SET is_read = 1 WHERE user_id = ? AND type = 'connect_request' AND actor_id = ?")
           ->execute([$uid, $fromUid]);
    } catch (Throwable $e) {
        error_log('markConnectRequestRead failed: ' . $e->getMessage());
    }
}

/** Display name + exam of a user, for notification text. */
function notifyUserLabel(PDO $db, string $uid): array {
    $s = $db->prepare('SELECT name, exam FROM users WHERE id = ?');
    $s->execute([$uid]);
    $r = $s->fetch() ?: [];
    $name = trim((string) ($r['name'] ?? ''));
    return [$name !== '' ? $name : 'A student', trim((string) ($r['exam'] ?? ''))];
}
