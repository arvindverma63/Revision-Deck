<?php
require_once __DIR__ . '/response.php';

/**
 * Verifies the group exists and the user is a member; aborts with 404/403 otherwise.
 */
function assertGroupMember(PDO $db, int $groupId, string $uid): void {
    $stmt = $db->prepare('SELECT id FROM study_groups WHERE id = ?');
    $stmt->execute([$groupId]);
    if (!$stmt->fetch()) {
        sendError('Group not found', 404);
    }

    $stmt = $db->prepare('SELECT id FROM group_members WHERE group_id = ? AND user_id = ?');
    $stmt->execute([$groupId, $uid]);
    if (!$stmt->fetch()) {
        sendError('Not a member of this group', 403);
    }
}

function assertGroupCreator(PDO $db, int $groupId, string $uid): array {
    $stmt = $db->prepare('SELECT * FROM study_groups WHERE id = ?');
    $stmt->execute([$groupId]);
    $group = $stmt->fetch();
    if (!$group) {
        sendError('Group not found', 404);
    }
    if (($group['creator_id'] ?? '') !== $uid) {
        sendError('Only the group creator can do this', 403);
    }
    return $group;
}

function generateInviteCode(): string {
    return bin2hex(random_bytes(5));
}

function groupInviteUrl(string $code): string {
    $base = rtrim($_ENV['APP_URL'] ?? 'https://revision.fakepicker.com', '/');
    return "$base/join/$code";
}

function ensureGroupInviteCode(PDO $db, int $groupId, ?string $existing = null): string {
    $code = trim((string) $existing);
    if ($code !== '') return $code;
    $code = generateInviteCode();
    $db->prepare('UPDATE study_groups SET invite_code = ? WHERE id = ?')->execute([$code, $groupId]);
    return $code;
}

function parseInviteCode(string $raw): string {
    $s = trim($raw);
    if ($s === '') return '';
    if (preg_match('#/join/([a-zA-Z0-9_-]{4,24})#', $s, $m)) {
        return strtolower($m[1]);
    }
    return strtolower(preg_replace('/[^a-zA-Z0-9_-]/', '', $s));
}

/**
 * Batch-loads polls, options, vote counts, and current user's votes keyed by poll_id.
 */
function loadPollsByIds(PDO $db, array $pollIds, string $uid): array {
    $ids = array_values(array_unique(array_filter(array_map('intval', $pollIds), fn($v) => $v > 0)));
    if (empty($ids)) return [];

    $placeholders = implode(',', array_fill(0, count($ids), '?'));

    $pollStmt = $db->prepare("SELECT * FROM group_polls WHERE id IN ($placeholders)");
    $pollStmt->execute($ids);
    $polls = [];
    foreach ($pollStmt->fetchAll() as $p) {
        $pid = (int) $p['id'];
        $polls[$pid] = $p;
    }
    if (empty($polls)) return [];

    $optStmt = $db->prepare("SELECT poll_id, opt_index, opt_text FROM group_poll_options WHERE poll_id IN ($placeholders) ORDER BY poll_id ASC, opt_index ASC");
    $optStmt->execute($ids);
    $optionsByPoll = [];
    foreach ($optStmt->fetchAll() as $o) {
        $optionsByPoll[(int) $o['poll_id']][] = [
            'index' => (int) $o['opt_index'],
            'text'  => $o['opt_text'],
        ];
    }

    $cntStmt = $db->prepare("SELECT poll_id, opt_index, COUNT(*) AS cnt FROM group_poll_votes WHERE poll_id IN ($placeholders) GROUP BY poll_id, opt_index");
    $cntStmt->execute($ids);
    $countsByPoll = [];
    foreach ($cntStmt->fetchAll() as $c) {
        $countsByPoll[(int) $c['poll_id']][(int) $c['opt_index']] = (int) $c['cnt'];
    }

    $voterStmt = $db->prepare("SELECT poll_id, COUNT(DISTINCT user_id) AS voters FROM group_poll_votes WHERE poll_id IN ($placeholders) GROUP BY poll_id");
    $voterStmt->execute($ids);
    $votersByPoll = [];
    foreach ($voterStmt->fetchAll() as $v) {
        $votersByPoll[(int) $v['poll_id']] = (int) $v['voters'];
    }

    $myStmt = $db->prepare("SELECT poll_id, opt_index FROM group_poll_votes WHERE user_id = ? AND poll_id IN ($placeholders) ORDER BY opt_index ASC");
    $myStmt->execute(array_merge([$uid], $ids));
    $myByPoll = [];
    foreach ($myStmt->fetchAll() as $m) {
        $myByPoll[(int) $m['poll_id']][] = (int) $m['opt_index'];
    }

    $out = [];
    foreach ($polls as $pid => $p) {
        $myVotes = $myByPoll[$pid] ?? [];
        $isQuiz = ($p['poll_type'] ?? 'poll') === 'quiz';
        $revealAnswer = $isQuiz && count($myVotes) > 0;

        $opts = [];
        foreach ($optionsByPoll[$pid] ?? [] as $o) {
            $idx = $o['index'];
            $opts[] = [
                'index' => $idx,
                'text'  => $o['text'],
                'votes' => $countsByPoll[$pid][$idx] ?? 0,
            ];
        }

        $explanation = trim((string) ($p['explanation'] ?? ''));
        $out[$pid] = [
            'id'              => $pid,
            'group_id'        => (int) $p['group_id'],
            'created_by'      => $p['created_by'],
            'question'        => $p['question'],
            'poll_type'       => $p['poll_type'],
            'allows_multiple' => (bool) $p['allows_multiple'],
            'total_voters'    => $votersByPoll[$pid] ?? 0,
            'my_votes'        => $myVotes,
            'correct_option'  => $revealAnswer && $p['correct_option'] !== null ? (int) $p['correct_option'] : null,
            'explanation'     => $revealAnswer && $explanation !== '' ? $explanation : null,
            'options'         => $opts,
        ];
    }

    return $out;
}

function loadUserAvatarsByIds(PDO $db, array $userIds): array {
    $ids = array_values(array_unique(array_filter(array_map('strval', $userIds), fn($v) => $v !== '')));
    if (empty($ids)) return [];
    $placeholders = implode(',', array_fill(0, count($ids), '?'));
    $stmt = $db->prepare("SELECT id, avatar_url FROM users WHERE id IN ($placeholders)");
    $stmt->execute($ids);
    $out = [];
    foreach ($stmt->fetchAll() as $r) {
        $url = trim((string) ($r['avatar_url'] ?? ''));
        if ($url !== '') $out[$r['id']] = $url;
    }
    return $out;
}

/**
 * Compact quote of a message for WhatsApp-style replies: who wrote it plus a one-line snippet.
 */
function replyPreviewFromRow(array $r, string $userId, string $userName): array {
    $img  = trim((string) ($r['image_url'] ?? ''));
    $type = (string) ($r['msg_type'] ?? 'text');
    $text = trim((string) preg_replace('/\s+/u', ' ', (string) ($r['message'] ?? '')));
    // Videos/files: quote as such; a file with no caption is quoted by its name.
    $mediaKind = (string) ($r['media_kind'] ?? '');
    if ($mediaKind !== '') {
        $type = $mediaKind;
        if ($text === '' && $mediaKind === 'file') $text = (string) ($r['media_name'] ?? '');
    }
    if (mb_strlen($text, 'UTF-8') > 160) {
        $text = mb_substr($text, 0, 157, 'UTF-8') . '…';
    }
    return [
        'id'        => (int) $r['id'],
        'user_id'   => $userId,
        'user_name' => $userName !== '' ? $userName : 'Student',
        'message'   => $text,
        'msg_type'  => $type,
        'image_url' => $img !== '' ? $img : null,
    ];
}

/** id => reply preview for messages of one group (ids from other groups are ignored). */
function loadGroupReplyPreviews(PDO $db, int $groupId, array $ids): array {
    $ids = array_values(array_unique(array_filter(array_map('intval', $ids), fn($v) => $v > 0)));
    if (!$ids) return [];
    $in   = implode(',', array_fill(0, count($ids), '?'));
    $stmt = $db->prepare(
        "SELECT m.id, m.user_id, m.user_name, m.message, m.msg_type, m.image_url, cm.kind AS media_kind, cm.file_name AS media_name
         FROM group_messages m LEFT JOIN chat_media cm ON cm.id = m.media_id
         WHERE m.group_id = ? AND m.id IN ($in)"
    );
    $stmt->execute(array_merge([$groupId], $ids));
    $out = [];
    foreach ($stmt->fetchAll() as $r) {
        $out[(int) $r['id']] = replyPreviewFromRow($r, (string) $r['user_id'], (string) $r['user_name']);
    }
    return $out;
}

function formatGroupMessageRow(array $row, ?array $poll = null, ?string $avatarUrl = null, ?array $replyTo = null): array {
    $img = trim((string) ($row['image_url'] ?? ''));
    $av = trim((string) ($avatarUrl ?? ($row['user_avatar'] ?? '')));
    return [
        'id'          => (int) $row['id'],
        'group_id'    => (int) $row['group_id'],
        'user_id'     => $row['user_id'],
        'user_name'   => $row['user_name'] ?: 'Student',
        'user_avatar' => $av !== '' ? $av : null,
        'message'     => $row['message'],
        'msg_type'    => $row['msg_type'] ?? 'text',
        'image_url'   => $img !== '' ? $img : null,
        'poll'        => $poll,
        'reply_to'    => $replyTo,
        'media'       => $row['media'] ?? null,
        'forwarded_from' => ($row['forwarded_from'] ?? '') !== '' ? $row['forwarded_from'] : null,
        'edited'      => !empty($row['edited_at']),
        'created_at'  => $row['created_at'],
    ];
}

function groupMessageSelectCols(): string {
    return "id, group_id, user_id, user_name, message, msg_type, image_url, poll_id, reply_to_id, media_id, forwarded_from, edited_at, "
         . "DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at";
}

function resolveSenderName(PDO $db, string $uid, string $fallback = ''): string {
    $stmt = $db->prepare('SELECT name FROM users WHERE id = ?');
    $stmt->execute([$uid]);
    $name = trim((string) ($stmt->fetchColumn() ?: ''));
    if ($name !== '') return $name;
    $fb = trim($fallback);
    return $fb !== '' ? $fb : 'Student';
}

/**
 * Member cap: groups created by a Pro member hold up to PRO_GROUP_MAX_MEMBERS, others FREE_GROUP_MAX_MEMBERS.
 * Returns [cap, current count, creator is Pro].
 */
function groupCapacity(PDO $db, int $groupId): array {
    require_once __DIR__ . '/ai_quota.php';
    $st = $db->prepare('SELECT creator_id FROM study_groups WHERE id = ?');
    $st->execute([$groupId]);
    $creator = (string) ($st->fetchColumn() ?: '');
    $pro = $creator !== '' && isUserPro($db, $creator);
    $st = $db->prepare('SELECT COUNT(*) FROM group_members WHERE group_id = ?');
    $st->execute([$groupId]);
    return [$pro ? PRO_GROUP_MAX_MEMBERS : FREE_GROUP_MAX_MEMBERS, (int) $st->fetchColumn(), $pro];
}

function assertGroupHasRoom(PDO $db, int $groupId): void {
    [$cap, $count, $pro] = groupCapacity($db, $groupId);
    if ($count >= $cap) {
        sendError($pro
            ? "Group is full (max $cap members)"
            : "Group is full ($cap members). When the group creator has Pro, groups hold up to " . PRO_GROUP_MAX_MEMBERS . ' members.');
    }
}
