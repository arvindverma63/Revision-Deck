<?php
require_once __DIR__ . '/response.php';

const MAX_CARDS_PER_DECK = 100;

function generateBoxShareCode(): string {
    return bin2hex(random_bytes(5));
}

function boxShareUrl(string $code): string {
    $base = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
    return "$base/box/$code";
}

function parseBoxShareCode(string $raw): string {
    $s = trim($raw);
    if ($s === '') return '';
    if (preg_match('#/box/([a-zA-Z0-9_-]{4,24})#', $s, $m)) {
        return strtolower($m[1]);
    }
    if (preg_match('/[?&](?:code|box_code)=([a-zA-Z0-9_-]{4,24})/', $s, $m)) {
        return strtolower($m[1]);
    }
    return strtolower(preg_replace('/[^a-zA-Z0-9_-]/', '', $s));
}

function ensureBoxShareCode(PDO $db, int $boxId, ?string $existing = null): string {
    $code = trim((string) $existing);
    if ($code !== '') return $code;
    $code = generateBoxShareCode();
    $db->prepare('UPDATE deck_boxes SET share_code = ? WHERE id = ?')->execute([$code, $boxId]);
    return $code;
}

/**
 * Verifies a deck box belongs to the authenticated user. Returns the box row.
 */
function assertBoxOwner(PDO $db, int $boxId, string $uid): array {
    $stmt = $db->prepare('SELECT * FROM deck_boxes WHERE id = ?');
    $stmt->execute([$boxId]);
    $box = $stmt->fetch();
    if (!$box) {
        sendError('Box not found', 404);
    }
    if (($box['user_id'] ?? '') !== $uid) {
        sendError('Not authorized for this box', 403);
    }
    return $box;
}

/**
 * Validates optional box_id for deck create/update. Returns normalized int or null.
 */
function resolveOwnedBoxId(PDO $db, mixed $rawBoxId, string $uid): ?int {
    if ($rawBoxId === null || $rawBoxId === '' || (int) $rawBoxId <= 0) {
        return null;
    }
    $boxId = (int) $rawBoxId;
    assertBoxOwner($db, $boxId, $uid);
    return $boxId;
}

function formatBoxRow(array $row, string $uid): array {
    $code = (string) ($row['share_code'] ?? '');
    return [
        'id'           => (int) $row['id'],
        'user_id'      => (string) $row['user_id'],
        'name'         => (string) ($row['name'] ?? ''),
        'subject'      => (string) ($row['subject'] ?? ''),
        'exam'         => (string) ($row['exam'] ?? ''),
        'description'  => (string) ($row['description'] ?? ''),
        'is_public'    => !empty($row['is_public']),
        'share_code'   => $code,
        'share_link'   => $code !== '' ? boxShareUrl($code) : '',
        'deck_count'   => (int) ($row['deck_count'] ?? 0),
        'total_cards'  => (int) ($row['total_cards'] ?? 0),
        'creator_name' => (string) ($row['creator_name'] ?? ''),
        'is_owner'     => ((string) ($row['user_id'] ?? '')) === $uid,
        'created_at'   => $row['created_at'] ?? null,
    ];
}

function fetchBoxRow(PDO $db, string $whereSql, mixed $param): ?array {
    $stmt = $db->prepare(
        "SELECT b.*, COALESCE(u.name, '') AS creator_name,
                COUNT(d.id) AS deck_count,
                COALESCE(SUM(d.card_count), 0) AS total_cards
         FROM deck_boxes b
         LEFT JOIN users u ON u.id = b.user_id
         LEFT JOIN decks d ON d.box_id = b.id
         WHERE $whereSql
         GROUP BY b.id"
    );
    $stmt->execute([$param]);
    $row = $stmt->fetch();
    return $row ?: null;
}

/**
 * Attaches user's practice_sessions stats (sessions, last_practiced_at, last_score) onto deck rows.
 */
function attachDeckPracticeStats(PDO $db, array &$decks, string $uid): void {
    if (!$decks) return;
    try {
        $ps = $db->prepare(
            "SELECT deck_id, COUNT(*) AS sessions,
                    DATE_FORMAT(MAX(created_at), '%Y-%m-%dT%H:%i:%sZ') AS last_practiced_at,
                    SUBSTRING_INDEX(GROUP_CONCAT(ROUND(known * 100 / NULLIF(total, 0)) ORDER BY created_at DESC), ',', 1) AS last_score
             FROM practice_sessions WHERE user_id = ? GROUP BY deck_id"
        );
        $ps->execute([$uid]);
        $stats = [];
        foreach ($ps->fetchAll() as $r) $stats[(int) $r['deck_id']] = $r;
        foreach ($decks as &$d) {
            $st = $stats[(int) $d['id']] ?? null;
            $d['sessions']          = $st ? (int) $st['sessions'] : 0;
            $d['last_practiced_at'] = $st['last_practiced_at'] ?? null;
            $d['last_score']        = $st && $st['last_score'] !== null ? (int) $st['last_score'] : null;
        }
        unset($d);
    } catch (PDOException $e) {
    }
}

/**
 * Enforces MAX_CARDS_PER_DECK on a deck and syncs accurate card_count.
 * Returns the current card count before insertion.
 */
function assertDeckHasCardRoom(PDO $db, int $deckId, int $toAdd = 1): int {
    $stmt = $db->prepare('SELECT COUNT(*) FROM cards WHERE deck_id = ?');
    $stmt->execute([$deckId]);
    $current = (int) $stmt->fetchColumn();
    if ($current + $toAdd > MAX_CARDS_PER_DECK) {
        $remaining = max(0, MAX_CARDS_PER_DECK - $current);
        $msg = $remaining === 0
            ? 'This deck has reached the maximum limit of ' . MAX_CARDS_PER_DECK . ' cards.'
            : 'Deck limit is ' . MAX_CARDS_PER_DECK . " cards ($remaining slots remaining).";
        sendError($msg, 422);
    }
    return $current;
}
