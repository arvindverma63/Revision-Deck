<?php
// Admin: change a contact message's status and/or its internal note.
// POST {id, status?: new|read|resolved, note?: string}
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$id     = (int) ($input['id'] ?? 0);
$status = isset($input['status']) ? (string) $input['status'] : null;
$note   = array_key_exists('note', $input) ? mb_substr(trim((string) $input['note']), 0, 4000) : null;
if ($id < 1) sendError('id is required');
if ($status !== null && !in_array($status, ['new', 'read', 'resolved'], true)) sendError('Invalid status');
if ($status === null && $note === null) sendError('Nothing to update');

$db = getDB();
$sets = [];
$params = [];
if ($status !== null) { $sets[] = 'status = ?'; $params[] = $status; }
if ($note !== null)   { $sets[] = 'admin_note = ?'; $params[] = $note === '' ? null : $note; }
$params[] = $id;
try {
    $db->prepare('UPDATE contact_messages SET ' . implode(', ', $sets) . ', updated_at = UTC_TIMESTAMP() WHERE id = ?')->execute($params);
} catch (PDOException $e) {
    // Before migration 033 (no admin_note / updated_at): status only.
    if ($status === null) sendError('Notes need the latest database update.', 503);
    $db->prepare('UPDATE contact_messages SET status = ? WHERE id = ?')->execute([$status, $id]);
}
sendSuccess(['id' => $id, 'status' => $status, 'note' => $note], 'Updated');