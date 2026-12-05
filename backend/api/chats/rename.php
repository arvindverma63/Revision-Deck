<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$input  = json_decode(file_get_contents('php://input'), true) ?? [];
$chatId = (int) ($input['chat_id'] ?? 0);
$topic  = mb_substr(trim((string) ($input['topic'] ?? '')), 0, 200);

if (!$chatId || $topic === '') {
    sendError('chat_id and topic are required');
}

getDB()->prepare('UPDATE ai_chats SET topic = ? WHERE id = ? AND user_id = ?')->execute([$topic, $chatId, $uid]);

sendSuccess([], 'Chat renamed');
