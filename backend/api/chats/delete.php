<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$chatId = (int) ($input['chat_id'] ?? 0);

if (!$chatId) {
    sendError('chat_id is required');
}

$db   = getDB();
$stmt = $db->prepare('SELECT id FROM ai_chats WHERE id = ? AND user_id = ?');
$stmt->execute([$chatId, $uid]);
if (!$stmt->fetch()) {
    sendError('Chat not found', 404);
}

$db->prepare('DELETE FROM ai_messages WHERE chat_id = ?')->execute([$chatId]);
$db->prepare('DELETE FROM ai_chats WHERE id = ?')->execute([$chatId]);

sendSuccess([], 'Chat deleted');
