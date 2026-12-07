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

function formatDmMessageRow(array $row, ?string $senderName = null, ?string $senderAvatar = null): array {
    $img = $row['image_url'] ?? null;
    if ($img === '') $img = null;
    $ts = $row['created_at'] ?? '';
    $iso = $ts !== '' ? (str_ends_with($ts, 'Z') ? $ts : str_replace(' ', 'T', $ts) . 'Z') : gmdate('Y-m-d\TH:i:s\Z');

    return [
        'id'          => (int) $row['id'],
        'sender_id'   => $row['sender_id'],
        'receiver_id' => $row['receiver_id'],
        'user_name'   => $senderName ?: 'Student',
        'user_avatar' => $senderAvatar ?: null,
        'message'     => (string) ($row['message'] ?? ''),
        'image_url'   => $img,
        'created_at'  => $iso,
    ];
}
