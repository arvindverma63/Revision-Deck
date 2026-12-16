<?php
/**
 * WhatsApp-style chat extras shared by DMs and group chats:
 * last seen / online, seen ticks (receipts) and message reactions.
 * All DATETIMEs are UTC.
 */

/** Seconds since the last request within which a user counts as "online". */
const ONLINE_WINDOW_SEC = 50;

function chatIso(?string $ts): ?string {
    if ($ts === null || $ts === '') return null;
    return str_ends_with($ts, 'Z') ? $ts : str_replace(' ', 'T', $ts) . 'Z';
}

/** Records that the user has the app open. Writes at most every 15 s per user. */
function touchLastSeen(PDO $db, string $uid): void {
    try {
        $db->prepare(
            'UPDATE users SET last_seen_at = UTC_TIMESTAMP()
             WHERE id = ? AND (last_seen_at IS NULL OR last_seen_at < UTC_TIMESTAMP() - INTERVAL 15 SECOND)'
        )->execute([$uid]);
    } catch (Throwable $e) {
        // Presence is best-effort (the column may not exist until the migration runs).
    }
}

/**
 * Presence of $peerId as seen by $viewerId: {online, last_seen (ISO|null), hidden}.
 * Like WhatsApp, if either side has turned "last seen" off, neither sees the other's.
 */
function peerPresence(PDO $db, string $viewerId, string $peerId): array {
    try {
        $stmt = $db->prepare(
            'SELECT id, last_seen_at, show_last_seen,
                    (last_seen_at IS NOT NULL AND last_seen_at >= UTC_TIMESTAMP() - INTERVAL ' . ONLINE_WINDOW_SEC . ' SECOND) AS online
             FROM users WHERE id IN (?, ?)'
        );
        $stmt->execute([$viewerId, $peerId]);
        $rows = [];
        foreach ($stmt->fetchAll() as $r) $rows[$r['id']] = $r;
    } catch (Throwable $e) {
        return ['online' => false, 'last_seen' => null, 'hidden' => true];
    }
    $peer   = $rows[$peerId] ?? null;
    $viewer = $rows[$viewerId] ?? null;
    if (!$peer) return ['online' => false, 'last_seen' => null, 'hidden' => true];
    $hidden = empty($peer['show_last_seen']) || ($viewer && empty($viewer['show_last_seen']));
    return [
        'online'    => !$hidden && !empty($peer['online']),
        'last_seen' => $hidden ? null : chatIso($peer['last_seen_at']),
        'hidden'    => $hidden,
    ];
}

// ─── DM receipts ────────────────────────────────────────────────────────────

/** Marks everything this user has received (from anyone) as delivered. Returns rows changed. */
function markDmsDelivered(PDO $db, string $uid): int {
    try {
        $stmt = $db->prepare(
            'UPDATE direct_messages SET delivered_at = UTC_TIMESTAMP()
             WHERE receiver_id = ? AND delivered_at IS NULL'
        );
        $stmt->execute([$uid]);
        return $stmt->rowCount();
    } catch (Throwable $e) {
        return 0;
    }
}

/** Marks messages from $peerId to $uid as read (the chat is open). Returns rows changed. */
function markDmsRead(PDO $db, string $uid, string $peerId): int {
    try {
        $stmt = $db->prepare(
            'UPDATE direct_messages
             SET read_at = UTC_TIMESTAMP(), delivered_at = COALESCE(delivered_at, UTC_TIMESTAMP())
             WHERE receiver_id = ? AND sender_id = ? AND read_at IS NULL'
        );
        $stmt->execute([$uid, $peerId]);
        return $stmt->rowCount();
    } catch (Throwable $e) {
        return 0;
    }
}

/**
 * How far the peer has received / read my messages: {delivered_up_to, read_up_to}.
 * My message with id <= read_up_to shows blue ticks, <= delivered_up_to grey double ticks.
 */
function dmReceipts(PDO $db, string $uid, string $peerId): array {
    try {
        $stmt = $db->prepare(
            'SELECT COALESCE(MAX(CASE WHEN delivered_at IS NOT NULL THEN id END), 0) AS delivered_up_to,
                    COALESCE(MAX(CASE WHEN read_at IS NOT NULL THEN id END), 0) AS read_up_to
             FROM direct_messages WHERE sender_id = ? AND receiver_id = ?'
        );
        $stmt->execute([$uid, $peerId]);
        $r = $stmt->fetch() ?: [];
        return [
            'delivered_up_to' => (int) ($r['delivered_up_to'] ?? 0),
            'read_up_to'      => (int) ($r['read_up_to'] ?? 0),
        ];
    } catch (Throwable $e) {
        return ['delivered_up_to' => 0, 'read_up_to' => 0];
    }
}

// ─── Group receipts ─────────────────────────────────────────────────────────

/** Starts a new member's receipts at the latest message, so older messages don't wait for them. */
function initGroupRead(PDO $db, int $groupId, string $uid): void {
    try {
        $db->prepare(
            'INSERT IGNORE INTO group_reads (group_id, user_id, last_delivered_id, last_read_id, delivered_at, read_at)
             SELECT ?, ?, COALESCE(MAX(id), 0), COALESCE(MAX(id), 0), UTC_TIMESTAMP(), UTC_TIMESTAMP()
             FROM group_messages WHERE group_id = ?'
        )->execute([$groupId, $uid, $groupId]);
    } catch (Throwable $e) {}
}

/** The member has read the group up to $lastId. Returns true if it moved forward. */
function markGroupRead(PDO $db, int $groupId, string $uid, int $lastId): bool {
    if ($lastId <= 0) return false;
    try {
        $stmt = $db->prepare(
            'INSERT INTO group_reads (group_id, user_id, last_delivered_id, last_read_id, delivered_at, read_at)
             VALUES (?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP())
             ON DUPLICATE KEY UPDATE
                read_at = IF(VALUES(last_read_id) > last_read_id, UTC_TIMESTAMP(), read_at),
                delivered_at = IF(VALUES(last_delivered_id) > last_delivered_id, UTC_TIMESTAMP(), delivered_at),
                last_read_id = GREATEST(last_read_id, VALUES(last_read_id)),
                last_delivered_id = GREATEST(last_delivered_id, VALUES(last_delivered_id))'
        );
        $stmt->execute([$groupId, $uid, $lastId, $lastId]);
        return $stmt->rowCount() > 0;
    } catch (Throwable $e) {
        return false;
    }
}

/** Marks every group message this user can see as delivered (called from the background sync). */
function markGroupsDelivered(PDO $db, string $uid): void {
    try {
        $db->prepare(
            'INSERT INTO group_reads (group_id, user_id, last_delivered_id, last_read_id, delivered_at)
             SELECT mem.group_id, ?, COALESCE(MAX(gm.id), 0), 0, UTC_TIMESTAMP()
             FROM group_members mem
             JOIN group_messages gm ON gm.group_id = mem.group_id
             WHERE mem.user_id = ?
             GROUP BY mem.group_id
             ON DUPLICATE KEY UPDATE
                delivered_at = IF(VALUES(last_delivered_id) > last_delivered_id, UTC_TIMESTAMP(), delivered_at),
                last_delivered_id = GREATEST(last_delivered_id, VALUES(last_delivered_id))'
        )->execute([$uid, $uid]);
    } catch (Throwable $e) {}
}

/**
 * Group-wide ticks for my messages: a message is read (blue) once every other member has read it,
 * delivered (grey double) once every other member has received it. null when I'm alone in the group.
 */
function groupReceipts(PDO $db, int $groupId, string $uid): ?array {
    try {
        $stmt = $db->prepare(
            'SELECT COUNT(*) AS others,
                    MIN(COALESCE(r.last_read_id, 0)) AS read_up_to,
                    MIN(GREATEST(COALESCE(r.last_delivered_id, 0), COALESCE(r.last_read_id, 0))) AS delivered_up_to
             FROM group_members m
             LEFT JOIN group_reads r ON r.group_id = m.group_id AND r.user_id = m.user_id
             WHERE m.group_id = ? AND m.user_id != ?'
        );
        $stmt->execute([$groupId, $uid]);
        $r = $stmt->fetch();
        if (!$r || (int) $r['others'] === 0) return null;
        return [
            'delivered_up_to' => (int) $r['delivered_up_to'],
            'read_up_to'      => (int) $r['read_up_to'],
        ];
    } catch (Throwable $e) {
        return null;
    }
}

/** "Message info" for one group message: who has read it and who has only received it. */
function groupMessageInfo(PDO $db, int $groupId, int $messageId, string $uid): array {
    $stmt = $db->prepare(
        'SELECT u.id, COALESCE(NULLIF(u.name, \'\'), \'Student\') AS name, u.avatar_url,
                COALESCE(r.last_read_id, 0) AS last_read_id, COALESCE(r.last_delivered_id, 0) AS last_delivered_id,
                r.read_at, r.delivered_at
         FROM group_members m
         JOIN users u ON u.id = m.user_id
         LEFT JOIN group_reads r ON r.group_id = m.group_id AND r.user_id = m.user_id
         WHERE m.group_id = ? AND m.user_id != ?
         ORDER BY u.name'
    );
    $stmt->execute([$groupId, $uid]);
    $read = $delivered = $pending = [];
    foreach ($stmt->fetchAll() as $r) {
        $person = ['id' => $r['id'], 'name' => $r['name'], 'avatar_url' => $r['avatar_url'] ?: null];
        if ((int) $r['last_read_id'] >= $messageId) {
            // read_at is when they last read the group, which is close to (and never before) this message.
            $read[] = $person + ['at' => chatIso($r['read_at'])];
        } elseif ((int) $r['last_delivered_id'] >= $messageId) {
            $delivered[] = $person + ['at' => chatIso($r['delivered_at'])];
        } else {
            $pending[] = $person;
        }
    }
    return ['read' => $read, 'delivered' => $delivered, 'pending' => $pending];
}

// ─── Reactions ──────────────────────────────────────────────────────────────

/** A single emoji (incl. skin tones / ZWJ sequences), no letters, digits or markup. */
function isValidReactionEmoji(string $emoji): bool {
    if ($emoji === '' || mb_strlen($emoji, 'UTF-8') > 10 || strlen($emoji) > 32) return false;
    return (bool) preg_match('/^[^\p{L}\p{N}\s<>&"\'`]+$/u', $emoji);
}

/**
 * Reactions for a set of messages: message_id => [{emoji, count, mine, users: [{id, name}]}],
 * most used emoji first.
 */
function loadReactions(PDO $db, string $kind, array $messageIds, string $uid): array {
    $ids = array_values(array_unique(array_filter(array_map('intval', $messageIds), fn($v) => $v > 0)));
    if (!$ids) return [];
    try {
        $in   = implode(',', array_fill(0, count($ids), '?'));
        $stmt = $db->prepare(
            "SELECT r.message_id, r.user_id, r.emoji, COALESCE(NULLIF(u.name, ''), 'Student') AS name
             FROM message_reactions r LEFT JOIN users u ON u.id = r.user_id
             WHERE r.kind = ? AND r.message_id IN ($in)
             ORDER BY r.id ASC"
        );
        $stmt->execute(array_merge([$kind], $ids));
        $rows = $stmt->fetchAll();
    } catch (Throwable $e) {
        return [];
    }
    $byMsg = [];
    foreach ($rows as $r) {
        $mid = (int) $r['message_id'];
        $e   = $r['emoji'];
        $byMsg[$mid][$e] ??= ['emoji' => $e, 'count' => 0, 'mine' => false, 'users' => []];
        $byMsg[$mid][$e]['count']++;
        if ($r['user_id'] === $uid) $byMsg[$mid][$e]['mine'] = true;
        $byMsg[$mid][$e]['users'][] = ['id' => $r['user_id'], 'name' => $r['name']];
    }
    $out = [];
    foreach ($byMsg as $mid => $list) {
        $list = array_values($list);
        usort($list, fn($a, $b) => $b['count'] <=> $a['count']);
        $out[$mid] = $list;
    }
    return $out;
}

/** JSON-friendly reactions map (keys as strings so an empty or sparse map stays an object). */
function reactionsMapJson(array $map): object {
    $obj = new stdClass();
    foreach ($map as $mid => $list) $obj->{(string) $mid} = $list;
    return $obj;
}

// ─── Typing ─────────────────────────────────────────────────────────────────

/** Seconds a "typing" ping lasts; the app re-sends while the person keeps typing. */
const TYPING_TTL_SEC = 6;

function groupTypingKey(int $groupId): string {
    return "g:$groupId";
}

function dmTypingKey(string $a, string $b): string {
    $pair = [$a, $b];
    sort($pair, SORT_STRING);
    return 'd:' . $pair[0] . ':' . $pair[1];
}

function setTyping(PDO $db, string $chatKey, string $uid, string $name, bool $typing): void {
    try {
        if ($typing) {
            $db->prepare(
                'INSERT INTO chat_typing (chat_key, user_id, user_name, typing_until)
                 VALUES (?, ?, ?, UTC_TIMESTAMP() + INTERVAL ' . TYPING_TTL_SEC . ' SECOND)
                 ON DUPLICATE KEY UPDATE user_name = VALUES(user_name), typing_until = VALUES(typing_until)'
            )->execute([$chatKey, $uid, mb_substr($name, 0, 100)]);
        } else {
            $db->prepare('DELETE FROM chat_typing WHERE chat_key = ? AND user_id = ?')->execute([$chatKey, $uid]);
        }
    } catch (Throwable $e) {
        // Typing is best-effort (the table may not exist until the migration runs).
    }
}

/** Who else is typing in this chat right now: [{id, name}]. */
function typingUsers(PDO $db, string $chatKey, string $uid): array {
    try {
        $st = $db->prepare(
            'SELECT user_id, user_name FROM chat_typing
             WHERE chat_key = ? AND user_id <> ? AND typing_until > UTC_TIMESTAMP() LIMIT 5'
        );
        $st->execute([$chatKey, $uid]);
        return array_map(fn($r) => ['id' => $r['user_id'], 'name' => $r['user_name'] ?: 'Someone'], $st->fetchAll());
    } catch (Throwable $e) {
        return [];
    }
}

/** First names of group members online now (respecting "last seen" privacy), up to $limit. */
function groupOnlineNames(PDO $db, int $groupId, string $uid, int $limit = 3): array {
    try {
        $st = $db->prepare(
            'SELECT u.name FROM group_members m JOIN users u ON u.id = m.user_id
             WHERE m.group_id = ? AND m.user_id <> ? AND u.show_last_seen = 1
               AND u.last_seen_at >= UTC_TIMESTAMP() - INTERVAL ' . ONLINE_WINDOW_SEC . ' SECOND
             ORDER BY u.last_seen_at DESC LIMIT ' . max(1, $limit)
        );
        $st->execute([$groupId, $uid]);
        return array_map(fn($n) => explode(' ', trim((string) $n) ?: 'Student')[0], $st->fetchAll(PDO::FETCH_COLUMN));
    } catch (Throwable $e) {
        return [];
    }
}