<?php
/**
 * Shared helpers for the public Threads feed (posts, likes, comments, reports).
 */

const POST_CATEGORIES   = ['general', 'exam', 'result', 'doubt', 'resource', 'motivation'];
const POST_MAX_CHARS    = 3000;
const COMMENT_MAX_CHARS = 1000;
const POST_HIDE_REPORTS = 5;   // distinct reporters before a post/comment is hidden automatically

function postIsoTime(?string $ts): ?string {
    if ($ts === null || $ts === '') return null;
    return gmdate('Y-m-d\TH:i:s\Z', strtotime($ts . ' UTC'));
}

/** Columns + joins for a post row, with the viewer's like state. Bind the viewer uid first. */
function postSelectSql(): string {
    return "SELECT p.id, p.user_id, p.exam, p.category, p.body, p.image_url, p.like_count, p.comment_count,
                   p.status, p.created_at, COALESCE(u.name, '') AS user_name, u.avatar_url AS user_avatar,
                   EXISTS(SELECT 1 FROM post_likes l WHERE l.post_id = p.id AND l.user_id = ?) AS liked
            FROM posts p LEFT JOIN users u ON u.id = p.user_id";
}

function formatPostRow(array $r, string $viewerUid): array {
    $img = trim((string) ($r['image_url'] ?? ''));
    $av  = trim((string) ($r['user_avatar'] ?? ''));
    $name = trim((string) ($r['user_name'] ?? ''));
    return [
        'id'            => (int) $r['id'],
        'user_id'       => (string) $r['user_id'],
        'user_name'     => $name !== '' ? $name : 'Student',
        'user_avatar'   => $av !== '' ? $av : null,
        'exam'          => (string) $r['exam'],
        'category'      => (string) $r['category'],
        'body'          => (string) $r['body'],
        'image_url'     => $img !== '' ? $img : null,
        'like_count'    => (int) $r['like_count'],
        'comment_count' => (int) $r['comment_count'],
        'liked'         => (bool) $r['liked'],
        'is_mine'       => (string) $r['user_id'] === $viewerUid,
        'created_at'    => postIsoTime($r['created_at']),
    ];
}

function formatCommentRow(array $r, string $viewerUid, string $postOwnerId): array {
    $av   = trim((string) ($r['user_avatar'] ?? ''));
    $name = trim((string) ($r['user_name'] ?? ''));
    $mine = (string) $r['user_id'] === $viewerUid;
    return [
        'id'          => (int) $r['id'],
        'post_id'     => (int) $r['post_id'],
        'user_id'     => (string) $r['user_id'],
        'user_name'   => $name !== '' ? $name : 'Student',
        'user_avatar' => $av !== '' ? $av : null,
        'body'        => (string) $r['body'],
        'is_mine'     => $mine,
        'is_author'   => (string) $r['user_id'] === $postOwnerId,
        'can_delete'  => $mine || $postOwnerId === $viewerUid,
        'created_at'  => postIsoTime($r['created_at']),
    ];
}

/** Loads a visible post or stops with 404. */
function loadVisiblePost(PDO $db, int $postId): array {
    $st = $db->prepare("SELECT id, user_id, status FROM posts WHERE id = ?");
    $st->execute([$postId]);
    $p = $st->fetch();
    if (!$p || $p['status'] !== 'visible') sendError('This post is no longer available', 404);
    return $p;
}

function recountPost(PDO $db, int $postId): void {
    $db->prepare(
        "UPDATE posts SET
            like_count    = (SELECT COUNT(*) FROM post_likes l WHERE l.post_id = posts.id),
            comment_count = (SELECT COUNT(*) FROM post_comments c WHERE c.post_id = posts.id AND c.status = 'visible')
         WHERE id = ?"
    )->execute([$postId]);
}

/** Simple per-user rate limit on a table with user_id + created_at. */
function assertPostRate(PDO $db, string $table, string $uid, int $max, int $minutes, string $what): void {
    if (!in_array($table, ['posts', 'post_comments', 'post_reports'], true)) return;
    $st = $db->prepare("SELECT COUNT(*) FROM $table WHERE user_id = ? AND created_at > UTC_TIMESTAMP() - INTERVAL $minutes MINUTE");
    $st->execute([$uid]);
    if ((int) $st->fetchColumn() >= $max) {
        sendError("You're $what too fast. Please wait a few minutes.", 429);
    }
}
