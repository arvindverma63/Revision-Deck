<?php
/**
 * Chat videos and files.
 *
 * The server is only a relay: an upload is kept in uploads/media/ for CHAT_MEDIA_TTL_HOURS and then
 * deleted. Phones save their own copy on first open (like WhatsApp), so nothing needs the server copy
 * afterwards. The chat_media row stays (name, size, duration, tiny preview) so old messages still render,
 * just with "expired" instead of a download button.
 */
require_once __DIR__ . '/response.php';

const CHAT_MEDIA_TTL_HOURS = 48;
const CHAT_MEDIA_MAX_BYTES = 50 * 1024 * 1024;   // 50 MB; videos are compressed on the phone first
const CHAT_MEDIA_MAX_THUMB = 24 * 1024;          // base64 chars of the preview kept in the database

/** Executables and scripts are refused outright; everything else is stored as opaque bytes. */
const CHAT_MEDIA_BLOCKED_EXT = ['exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'ps1', 'vbs', 'js', 'jar', 'apk', 'sh', 'php', 'phtml', 'html', 'htm', 'svg'];

function chatMediaRoot(): string {
    return (realpath(__DIR__ . '/../uploads') ?: (__DIR__ . '/../uploads')) . DIRECTORY_SEPARATOR . 'media';
}

/** Files are served as downloads only (never rendered by the browser) and can't be listed. */
function ensureChatMediaDir(string $sub): string {
    $root = chatMediaRoot();
    $dir  = $root . DIRECTORY_SEPARATOR . $sub;
    if (!is_dir($dir) && !@mkdir($dir, 0755, true)) {
        sendError('Could not prepare media storage', 500);
    }
    $ht = $root . DIRECTORY_SEPARATOR . '.htaccess';
    if (!is_file($ht)) {
        @file_put_contents($ht,
            "Options -Indexes\n"
            . "<FilesMatch \"\\.(php|phtml|php3|php4|php5|phps|cgi|pl|sh)\$\">\n  Require all denied\n</FilesMatch>\n"
            . "ForceType application/octet-stream\n"
            . "<IfModule mod_headers.c>\n"
            . "  Header set Content-Disposition attachment\n"
            . "  Header set X-Content-Type-Options nosniff\n"
            . "  Header set Cache-Control \"private, max-age=172800\"\n"
            . "</IfModule>\n");
    }
    return $dir;
}

function chatMediaIso(?string $ts): ?string {
    if ($ts === null || $ts === '') return null;
    return str_replace(' ', 'T', $ts) . 'Z';
}

/** Public shape of one media row; url is null once the server copy is gone. */
function chatMediaJson(array $r): array {
    $path    = (string) ($r['path'] ?? '');
    $expires = strtotime(((string) $r['expires_at']) . ' UTC');
    $alive   = $path !== '' && $expires !== false && $expires > time();
    $appUrl  = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
    $thumb   = (string) ($r['thumb'] ?? '');
    return [
        'id'          => (int) $r['id'],
        'kind'        => (string) $r['kind'],
        'name'        => (string) $r['file_name'],
        'mime'        => (string) $r['mime'],
        'size'        => (int) $r['size_bytes'],
        'duration_ms' => isset($r['duration_ms']) ? (int) $r['duration_ms'] : null,
        'width'       => isset($r['width']) ? (int) $r['width'] : null,
        'height'      => isset($r['height']) ? (int) $r['height'] : null,
        'thumb'       => $thumb !== '' ? $thumb : null,
        'url'         => $alive ? $appUrl . '/backend/uploads/media/' . $path : null,
        'expires_at'  => chatMediaIso((string) $r['expires_at']),
        'expired'     => !$alive,
    ];
}

/** id => chatMediaJson for the given ids. */
function loadChatMediaByIds(PDO $db, array $ids): array {
    $ids = array_values(array_unique(array_filter(array_map('intval', $ids), fn($v) => $v > 0)));
    if (!$ids) return [];
    $in = implode(',', array_fill(0, count($ids), '?'));
    try {
        $st = $db->prepare("SELECT * FROM chat_media WHERE id IN ($in)");
        $st->execute($ids);
    } catch (Throwable $e) {
        return [];   // before migration 027
    }
    $out = [];
    foreach ($st->fetchAll() as $r) $out[(int) $r['id']] = chatMediaJson($r);
    return $out;
}

/** Adds a 'media' key to every message row that has a media_id (one query for all rows). */
function withChatMedia(PDO $db, array $rows): array {
    $byId = loadChatMediaByIds($db, array_map(fn($r) => (int) ($r['media_id'] ?? 0), $rows));
    foreach ($rows as &$r) {
        $mid = (int) ($r['media_id'] ?? 0);
        $r['media'] = $mid > 0 ? ($byId[$mid] ?? null) : null;
    }
    return $rows;
}

/** Short text for chat lists and notifications: the caption, or what was sent. */
function chatMediaLabel(?array $media, string $caption = ''): string {
    $caption = trim($caption);
    if (!$media) return $caption;
    $icon = $media['kind'] === 'video' ? '🎬' : '📎';
    $what = $media['kind'] === 'video' ? 'Video' : ($media['name'] ?: 'File');
    return $icon . ' ' . ($caption !== '' ? $caption : $what);
}

/** The uploader's own media that can be attached to a message, or an error. */
function requireOwnChatMedia(PDO $db, int $mediaId, string $uid): array {
    $st = $db->prepare('SELECT * FROM chat_media WHERE id = ? AND uploader_id = ?');
    $st->execute([$mediaId, $uid]);
    $row = $st->fetch();
    if (!$row) sendError('Attachment not found', 404);
    $media = chatMediaJson($row);
    if ($media['expired']) sendError('This attachment has expired; please send it again');
    return $media;
}

/**
 * Stores one uploaded file. $meta: kind, name, duration_ms, width, height, thumb (base64 JPEG).
 * Returns chatMediaJson of the new row.
 */
function saveChatMedia(PDO $db, string $uid, array $file, array $meta): array {
    $err = (int) ($file['error'] ?? UPLOAD_ERR_NO_FILE);
    if ($err === UPLOAD_ERR_INI_SIZE || $err === UPLOAD_ERR_FORM_SIZE) {
        sendError('File is too large (max ' . (CHAT_MEDIA_MAX_BYTES >> 20) . ' MB)', 413);
    }
    if ($err !== UPLOAD_ERR_OK || !is_uploaded_file((string) $file['tmp_name'])) {
        sendError('Upload failed, please try again');
    }
    $size = (int) filesize($file['tmp_name']);
    if ($size <= 0) sendError('File is empty');
    if ($size > CHAT_MEDIA_MAX_BYTES) sendError('File is too large (max ' . (CHAT_MEDIA_MAX_BYTES >> 20) . ' MB)', 413);

    $kind = ($meta['kind'] ?? '') === 'video' ? 'video' : 'file';
    $name = trim((string) ($meta['name'] ?? '')) ?: (string) ($file['name'] ?? 'file');
    $name = preg_replace('/[\x00-\x1F\x7F\/\\\\:*?"<>|]+/u', '_', $name);
    $name = mb_substr(trim($name, " ._"), -120, null, 'UTF-8') ?: ($kind === 'video' ? 'video.mp4' : 'file');
    $ext  = strtolower(pathinfo($name, PATHINFO_EXTENSION));
    if (in_array($ext, CHAT_MEDIA_BLOCKED_EXT, true)) {
        sendError('This file type can\'t be sent');
    }

    $mime = 'application/octet-stream';
    if (function_exists('finfo_open')) {
        $fi = finfo_open(FILEINFO_MIME_TYPE);
        $detected = $fi ? (string) finfo_file($fi, $file['tmp_name']) : '';
        if ($detected !== '') $mime = $detected;
    }
    if ($kind === 'video' && !str_starts_with($mime, 'video/') && $mime !== 'application/octet-stream') {
        sendError('That is not a video file');
    }

    $thumb = preg_replace('/\s+/', '', (string) ($meta['thumb'] ?? ''));
    if ($thumb !== '' && (strlen($thumb) > CHAT_MEDIA_MAX_THUMB || base64_decode($thumb, true) === false)) {
        $thumb = '';   // a preview is optional; never let it bloat the database
    }
    $int = fn($k, $max) => (isset($meta[$k]) && is_numeric($meta[$k]) && (int) $meta[$k] > 0)
        ? min((int) $meta[$k], $max) : null;

    // Stored under a random name with no real extension: the server never runs or renders it.
    $sub   = gmdate('Ymd');
    $dir   = ensureChatMediaDir($sub);
    $token = bin2hex(random_bytes(16));
    $dest  = $dir . DIRECTORY_SEPARATOR . $token . '.bin';
    if (!@move_uploaded_file($file['tmp_name'], $dest)) {
        sendError('Could not save the file', 500);
    }
    @chmod($dest, 0644);

    $db->prepare(
        'INSERT INTO chat_media (token, uploader_id, kind, file_name, mime, size_bytes, duration_ms, width, height,
                                 thumb, path, created_at, expires_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP(), UTC_TIMESTAMP() + INTERVAL ' . CHAT_MEDIA_TTL_HOURS . ' HOUR)'
    )->execute([
        $token, $uid, $kind, $name, mb_substr($mime, 0, 128), $size,
        $int('duration_ms', 24 * 3600 * 1000), $int('width', 10000), $int('height', 10000),
        $thumb !== '' ? $thumb : null, $sub . '/' . $token . '.bin',
    ]);
    $st = $db->prepare('SELECT * FROM chat_media WHERE id = ?');
    $st->execute([(int) $db->lastInsertId()]);
    return chatMediaJson($st->fetch());
}

/**
 * Deletes server copies older than the TTL (and their empty day folders). Cheap to call often:
 * it runs on a share of uploads and from cron/cleanup_media.php, whichever comes first.
 */
/** Expires a video/file once no message uses it any more (forwarded copies share the original's media). */
function expireChatMediaIfUnused(PDO $db, int $mediaId): void {
    if ($mediaId < 1) return;
    $g = $db->prepare('SELECT COUNT(*) FROM group_messages WHERE media_id = ?');
    $g->execute([$mediaId]);
    $d = $db->prepare('SELECT COUNT(*) FROM direct_messages WHERE media_id = ?');
    $d->execute([$mediaId]);
    if ((int) $g->fetchColumn() + (int) $d->fetchColumn() > 0) return;
    $db->prepare('UPDATE chat_media SET expires_at = UTC_TIMESTAMP() - INTERVAL 1 SECOND WHERE id = ?')->execute([$mediaId]);
}

function cleanupExpiredChatMedia(PDO $db, int $limit = 200): int {
    try {
        $st = $db->prepare(
            "SELECT id, path FROM chat_media WHERE path IS NOT NULL AND expires_at <= UTC_TIMESTAMP() ORDER BY id LIMIT $limit"
        );
        $st->execute();
        $rows = $st->fetchAll();
    } catch (Throwable $e) {
        return 0;
    }
    $root = chatMediaRoot();
    $done = [];
    foreach ($rows as $r) {
        $rel = (string) $r['path'];
        if (preg_match('#^\d{8}/[a-f0-9]{32}\.bin$#', $rel)) {
            $abs = $root . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel);
            if (is_file($abs)) @unlink($abs);
            $dayDir = dirname($abs);
            if (is_dir($dayDir) && count(scandir($dayDir)) <= 2) @rmdir($dayDir);
        }
        $done[] = (int) $r['id'];
    }
    if ($done) {
        $in = implode(',', array_fill(0, count($done), '?'));
        $db->prepare("UPDATE chat_media SET path = NULL WHERE id IN ($in)")->execute($done);
    }
    return count($done);
}
