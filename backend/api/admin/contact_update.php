<?php
// Admin: change a contact message's status.
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/admin.php';

requireAdmin();
$input  = json_decode(file_get_contents('php://input'), true) ?: [];
$id     = (int) ($input['id'] ?? 0);
$status = (string) ($input['status'] ?? '');
if ($id < 1 || !in_array($status, ['new', 'read', 'resolved'], true)) sendError('id and a valid status are required');

$st = getDB()->prepare('UPDATE contact_messages SET status = ? WHERE id = ?');
$st->execute([$status, $id]);
sendSuccess(['id' => $id, 'status' => $status], 'Updated');
