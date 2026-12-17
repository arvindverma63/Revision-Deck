<?php
/**
 * Shared helpers for 1-on-1 study partner direct messaging.
 */

function dmFcmTopic(string $uidA, string $uidB): string {
    $pair = [$uidA, $uidB];
    sort($pair, SORT_STRING);
    $cleanA = preg_replace('/[^A-Za-z0-9_.~-]/', '', $pair[0]);
    $cleanB = preg_replace('/[^A-Za-z0-9_.~-]/', '', $pair[1]);
    return "dm_{$cleanA}_{$cleanB}";
}

function dmVisibleWhereSql(string $alias = ''): string {
    $p = $alias !== '' ? rtrim($alias, '.') . '.' : '';
    return "(({$p}sender_id = ? AND {$p}receiver_id = ? AND {$p}deleted_by_sender = 0) "
         . "OR ({$p}sender_id = ? AND {$p}receiver_id = ? AND {$p}deleted_by_receiver = 0))";
}

function isDmMuted(PDO $db, string $userId, string $peerId): bool {
    $stmt = $db->prepare('SELECT muted FROM dm_chat_settings WHERE user_id = ? AND peer_id = ?');
    $stmt->execute([$userId, $peerId]);
    return !empty($stmt->fetchColumn());
}

function dmMutedPeersMap(PDO $db, string $userId): array {
    $stmt = $db->prepare('SELECT peer_id FROM dm_chat_settings WHERE user_id = ? AND muted = 1');
    $stmt->execute([$userId]);
    $map = [];
    foreach ($stmt->fetchAll(PDO::FETCH_COLUMN) as $peerId) {
        $map[(string) $peerId] = true;
    }
    return $map;
}

/**
 * id => reply preview for DMs between two users (either direction; other conversations are ignored).
 * Needs replyPreviewFromRow() from utils/groups.php.
 */
function loadDmReplyPreviews(PDO $db, string $uidA, string $uidB, array $ids): array {
    $ids = array_values(array_unique(array_filter(array_map('intval', $ids), fn($v) => $v > 0)));
    if (!$ids) return [];
    $in   = implode(',', array_fill(0, count($ids), '?'));
    $stmt = $db->prepare(
        "SELECT d.id, d.sender_id, d.message, d.image_url, COALESCE(u.name, '') AS user_name,
                cm.kind AS media_kind, cm.file_name AS media_name
         FROM direct_messages d LEFT JOIN users u ON u.id = d.sender_id
         LEFT JOIN chat_media cm ON cm.id = d.media_id
         WHERE d.id IN ($in)
           AND ((d.sender_id = ? AND d.receiver_id = ?) OR (d.sender_id = ? AND d.receiver_id = ?))"
    );
    $stmt->execute(array_merge($ids, [$uidA, $uidB, $uidB, $uidA]));
    $out = [];
    foreach ($stmt->fetchAll() as $r) {
        $out[(int) $r['id']] = replyPreviewFromRow($r, (string) $r['sender_id'], (string) $r['user_name']);
    }
    return $out;
}

function formatDmMessageRow(array $row, ?string $senderName = null, ?string $senderAvatar = null, ?array $replyTo = null): array {
    $img = $row['image_url'] ?? null;
    if ($img === '') $img = null;
    $ts = $row['created_at'] ?? '';
    $iso = $ts !== '' ? (str_ends_with($ts, 'Z') ? $ts : str_replace(' ', 'T', $ts) . 'Z') : gmdate('Y-m-d\TH:i:s\Z');
    $editedTs = $row['edited_at'] ?? null;
    $editedIso = ($editedTs !== null && $editedTs !== '')
        ? (str_ends_with($editedTs, 'Z') ? $editedTs : str_replace(' ', 'T', $editedTs) . 'Z')
        : null;

    return [
        'id'          => (int) $row['id'],
        'sender_id'   => $row['sender_id'],
        'receiver_id' => $row['receiver_id'],
        'user_name'   => $senderName ?: 'Student',
        'user_avatar' => $senderAvatar ?: null,
        'message'     => (string) ($row['message'] ?? ''),
        'image_url'   => $img,
        'edited'      => $editedIso !== null,
        'edited_at'   => $editedIso,
        'reply_to'    => $replyTo,
        'media'       => $row['media'] ?? null,
        'forwarded_from' => ($row['forwarded_from'] ?? '') !== '' ? $row['forwarded_from'] : null,
        'created_at'  => $iso,
    ];
}
