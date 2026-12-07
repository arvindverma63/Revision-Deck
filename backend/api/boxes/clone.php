<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/boxes.php';

$uid       = authenticate();
$input     = json_decode(file_get_contents('php://input'), true) ?? [];
$boxId     = (int) ($input['box_id'] ?? 0);
$shareCode = parseBoxShareCode((string) ($input['share_code'] ?? $input['code'] ?? ''));

if (!$boxId && $shareCode === '') {
    sendError('box_id or share_code is required');
}

$db    = getDB();
$where = $boxId ? 'id = ?' : 'share_code = ?';
$param = $boxId ?: $shareCode;

$stmt = $db->prepare("SELECT * FROM deck_boxes WHERE $where");
$stmt->execute([$param]);
$srcBox = $stmt->fetch();
if (!$srcBox) {
    sendError('Box not found', 404);
}

$isOwner     = ($srcBox['user_id'] ?? '') === $uid;
$isPublic    = !empty($srcBox['is_public']);
$hasValidKey = $shareCode !== '' && hash_equals((string) ($srcBox['share_code'] ?? ''), $shareCode);

if (!$isOwner && !$isPublic && !$hasValidKey) {
    sendError('This box is private', 403);
}

$srcDecksStmt = $db->prepare('SELECT * FROM decks WHERE box_id = ? ORDER BY created_at ASC');
$srcDecksStmt->execute([(int) $srcBox['id']]);
$srcDecks = $srcDecksStmt->fetchAll();

$db->beginTransaction();
try {
    $newCode = generateBoxShareCode();
    $newName = trim((string) ($input['name'] ?? '')) ?: (string) $srcBox['name'];
    if ($isOwner && empty($input['name'])) {
        $newName = mb_substr($newName . ' (Copy)', 0, 150);
    }

    $insBox = $db->prepare(
        'INSERT INTO deck_boxes (user_id, name, subject, exam, description, is_public, share_code)
         VALUES (?, ?, ?, ?, ?, 0, ?)'
    );
    $insBox->execute([
        $uid,
        $newName,
        (string) ($srcBox['subject'] ?? ''),
        (string) ($srcBox['exam'] ?? ''),
        (string) ($srcBox['description'] ?? ''),
        $newCode,
    ]);
    $newBoxId = (int) $db->lastInsertId();

    $insDeck = $db->prepare(
        'INSERT INTO decks (user_id, box_id, title, exam, subject, is_public, card_count)
         VALUES (?, ?, ?, ?, ?, 0, ?)'
    );
    $selCards = $db->prepare(
        'SELECT question, answer, difficulty FROM cards WHERE deck_id = ? ORDER BY created_at ASC LIMIT ' . MAX_CARDS_PER_DECK
    );
    $insCard = $db->prepare(
        'INSERT INTO cards (deck_id, question, answer, difficulty) VALUES (?, ?, ?, ?)'
    );

    foreach ($srcDecks as $d) {
        $selCards->execute([(int) $d['id']]);
        $cards = $selCards->fetchAll();
        $insDeck->execute([
            $uid,
            $newBoxId,
            (string) $d['title'],
            (string) ($d['exam'] ?? ''),
            (string) ($d['subject'] ?? ''),
            count($cards),
        ]);
        $newDeckId = (int) $db->lastInsertId();
        foreach ($cards as $c) {
            $insCard->execute([$newDeckId, $c['question'], $c['answer'], $c['difficulty'] ?: 'medium']);
        }
    }

    $db->commit();
} catch (Throwable $e) {
    if ($db->inTransaction()) $db->rollBack();
    sendError('Could not save box: ' . $e->getMessage(), 500);
}

$cloned = fetchBoxRow($db, 'b.id = ?', $newBoxId);

sendSuccess(formatBoxRow($cloned, $uid), 'Box saved to My decks');
