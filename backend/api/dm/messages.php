<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';
require_once __DIR__ . '/../../utils/dm.php';
require_once __DIR__ . '/../../utils/fcm.php';
require_once __DIR__ . '/../../utils/chat_meta.php';
require_once __DIR__ . '/../../utils/chat_media.php';

$uid     = authenticate();
$peerId  = trim((string) ($_GET['peer_id'] ?? ''));
$afterId = max(0, (int) ($_GET['after_id'] ?? 0));

if ($peerId === '' || $peerId === $uid) {
    sendError('Valid peer_id is required');
}

$db = getDB();
$uStmt = $db->prepare('SELECT id FROM users WHERE id = ?');
$uStmt->execute([$peerId]);
if (!$uStmt->fetch()) {
    sendError('User not found', 404);
}

// The chat is open: I'm online, and everything the peer sent me is now read (blue ticks for them).
touchLastSeen($db, $uid);
if (markDmsRead($db, $uid, $peerId) > 0) {
    fcmSendTopic(dmFcmTopic($uid, $peerId), [
        'type'      => 'direct_chat_receipt',
        'dm_topic'  => dmFcmTopic($uid, $peerId),
        'reader_id' => $uid,
    ]);
}

$visWhere  = dmVisibleWhereSql();
$visParams = [$uid, $peerId, $peerId, $uid];
$cols      = 'id, sender_id, receiver_id, message, image_url, reply_to_id, media_id, forwarded_from, edited_at, created_at';

if ($afterId > 0) {
    $stmt = $db->prepare(
        "SELECT $cols FROM direct_messages
         WHERE $visWhere AND id > ?
         ORDER BY id ASC LIMIT 100"
    );
    $stmt->execute(array_merge($visParams, [$afterId]));
    $rows = $stmt->fetchAll();

    // Also detect any edits on existing messages (id <= afterId)
    $edStmt = $db->prepare(
        "SELECT $cols FROM direct_messages
         WHERE $visWhere AND id <= ? AND edited_at IS NOT NULL
         ORDER BY id DESC LIMIT 100"
    );
    $edStmt->execute(array_merge($visParams, [$afterId]));
    $editedRows = $edStmt->fetchAll();
} else {
    $stmt = $db->prepare(
        "SELECT * FROM (
            SELECT $cols FROM direct_messages
            WHERE $visWhere
            ORDER BY id DESC LIMIT 100
         ) sub ORDER BY id ASC"
    );
    $stmt->execute($visParams);
    $rows       = $stmt->fetchAll();
    $editedRows = [];
}

$idStmt = $db->prepare(
    "SELECT id FROM direct_messages WHERE $visWhere ORDER BY id DESC LIMIT 100"
);
$idStmt->execute($visParams);
$activeIds = array_map('intval', $idStmt->fetchAll(PDO::FETCH_COLUMN));

$rows       = withChatMedia($db, $rows);
$editedRows = withChatMedia($db, $editedRows);

$namesById   = [];
$avatarsById = loadUserAvatarsByIds($db, [$uid, $peerId]);
$nameStmt    = $db->prepare('SELECT id, name FROM users WHERE id IN (?, ?)');
$nameStmt->execute([$uid, $peerId]);
foreach ($nameStmt->fetchAll() as $u) {
    $namesById[$u['id']] = $u['name'] ?: 'Student';
}

$repliesById = loadDmReplyPreviews(
    $db,
    $uid,
    $peerId,
    array_map(fn($r) => (int) ($r['reply_to_id'] ?? 0), array_merge($rows, $editedRows))
);

$formatFn = fn($r) => formatDmMessageRow(
    $r,
    $namesById[$r['sender_id']] ?? 'Student',
    $avatarsById[$r['sender_id']] ?? null,
    ((int) ($r['reply_to_id'] ?? 0)) > 0 ? ($repliesById[(int) $r['reply_to_id']] ?? null) : null
);

sendSuccess([
    'messages'        => array_map($formatFn, $rows),
    'edited_messages' => array_map($formatFn, $editedRows),
    'active_ids'      => $activeIds,
    // Reactions for every loaded message (the latest 100), so changes on older messages sync too.
    'reactions'       => reactionsMapJson(loadReactions($db, 'dm', $activeIds, $uid)),
    'receipts'        => dmReceipts($db, $uid, $peerId),
    'presence'        => peerPresence($db, $uid, $peerId),
    'typing'          => typingUsers($db, dmTypingKey($uid, $peerId), $uid) !== [],
    'is_muted'        => isDmMuted($db, $uid, $peerId),
    'fcm_topic'       => dmFcmTopic($uid, $peerId),
    'fcm_enabled'     => fcmConfigured(),
]);
