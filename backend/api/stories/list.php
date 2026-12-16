<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid = authenticate();
$db  = getDB();

// Active stories from self, groupmates, and peers preparing for the same exam.
$meStmt = $db->prepare('SELECT exam FROM users WHERE id = ?');
$meStmt->execute([$uid]);
$myExam = trim((string) ($meStmt->fetchColumn() ?: ''));

$stmt = $db->prepare(
    "SELECT s.id, s.user_id, s.image_url, s.caption,
            DATE_FORMAT(s.created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at,
            DATE_FORMAT(s.expires_at, '%Y-%m-%dT%H:%i:%sZ') AS expires_at,
            u.name AS user_name, u.avatar_url, u.exam,
            EXISTS(SELECT 1 FROM story_views v WHERE v.story_id = s.id AND v.viewer_id = ?) AS seen,
            (SELECT COUNT(*) FROM story_views v2 WHERE v2.story_id = s.id) AS views_count
     FROM user_stories s
     JOIN users u ON u.id = s.user_id
     WHERE s.expires_at > UTC_TIMESTAMP()
       AND u.blocked_at IS NULL
       AND (
           s.user_id = ?
           OR s.user_id IN (
               SELECT gm2.user_id
               FROM group_members gm1
               JOIN group_members gm2 ON gm2.group_id = gm1.group_id
               WHERE gm1.user_id = ?
           )
           OR (? != '' AND u.exam = ?)
       )
     ORDER BY (s.user_id = ?) DESC, s.id ASC"
);
$stmt->execute([$uid, $uid, $uid, $myExam, $myExam, $uid]);
$rows = $stmt->fetchAll();

$byUser = [];
foreach ($rows as $r) {
    $suid = $r['user_id'];
    if (!isset($byUser[$suid])) {
        $byUser[$suid] = [
            'user_id'     => $suid,
            'user_name'   => $r['user_name'] ?: 'Student',
            'avatar_url'  => $r['avatar_url'] ?: null,
            'exam'        => $r['exam'] ?? '',
            'is_me'       => $suid === $uid,
            'has_unseen'  => false,
            'latest_at'   => $r['created_at'],
            'stories'     => [],
        ];
    }
    $seen = $suid === $uid ? true : (bool) $r['seen'];
    if (!$seen) {
        $byUser[$suid]['has_unseen'] = true;
    }
    $byUser[$suid]['latest_at'] = $r['created_at'];
    $byUser[$suid]['stories'][] = [
        'id'          => (int) $r['id'],
        'image_url'   => $r['image_url'],
        'caption'     => $r['caption'] ?: null,
        'created_at'  => $r['created_at'],
        'expires_at'  => $r['expires_at'],
        'seen'        => $seen,
        'views_count' => $suid === $uid ? (int) $r['views_count'] : null,
    ];
}

$groups = array_values($byUser);
usort($groups, function ($a, $b) {
    if ($a['is_me'] !== $b['is_me']) return $a['is_me'] ? -1 : 1;
    if ($a['has_unseen'] !== $b['has_unseen']) return $a['has_unseen'] ? -1 : 1;
    return strcmp($b['latest_at'], $a['latest_at']);
});

sendSuccess($groups);
