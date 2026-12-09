<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/groups.php';

$uid = authenticate();
$db  = getDB();

// Groups I'm in, with member count and the latest message for a chat-list preview,
// most recently active first (groups without messages fall back to their creation time).
$stmt = $db->prepare(
    'SELECT g.*,
            (SELECT COUNT(*) FROM group_members m WHERE m.group_id = g.id) AS member_count,
            lm.message   AS last_message,
            CASE WHEN lm.image_url IS NOT NULL AND lm.image_url <> \'\' THEN \'image\' ELSE lm.msg_type END AS last_type,
            lm.user_id   AS last_user_id,
            lm.user_name AS last_user_name,
            lm.created_at AS last_at
     FROM study_groups g
     JOIN group_members gm ON gm.group_id = g.id AND gm.user_id = ?
     LEFT JOIN group_messages lm ON lm.id = (SELECT MAX(x.id) FROM group_messages x WHERE x.group_id = g.id)
     ORDER BY COALESCE(lm.created_at, g.created_at) DESC'
);
$stmt->execute([$uid]);
$rows = $stmt->fetchAll();

foreach ($rows as &$r) {
    $code = ensureGroupInviteCode($db, (int) $r['id'], $r['invite_code'] ?? null);
    $r['invite_code'] = $code;
    $r['invite_link'] = groupInviteUrl($code);
    // Message timestamps are stored in UTC.
    $r['last_at'] = $r['last_at'] ? gmdate('Y-m-d\TH:i:s\Z', strtotime($r['last_at'] . ' UTC')) : null;
    $r['last_from_me'] = $r['last_user_id'] !== null && $r['last_user_id'] === $uid;
}
unset($r);

sendSuccess($rows);
