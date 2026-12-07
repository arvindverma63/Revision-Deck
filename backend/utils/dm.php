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

function formatDmMessageRow(array $row, ?string $senderName = null, ?string $senderAvatar = null): array {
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
        'created_at'  => $iso,
    ];
}
