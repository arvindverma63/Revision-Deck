<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid    = authenticate();
$chatId = (int) ($_GET['chat_id'] ?? 0);
$db     = getDB();

$chat = $db->prepare("SELECT id, topic, exam FROM ai_chats WHERE id = ? AND user_id = ?");
$chat->execute([$chatId, $uid]);
$c = $chat->fetch();
if (!$c) {
    sendError('Chat not found', 404);
}

$stmt = $db->prepare(
    "SELECT id, role, content, display, DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS created_at
     FROM ai_messages WHERE chat_id = ? ORDER BY id"
);
$stmt->execute([$chatId]);

sendSuccess([
    'chat'     => ['id' => (int) $c['id'], 'topic' => $c['topic'], 'exam' => $c['exam']],
    'messages' => array_map(fn($m) => [
        'id'         => (int) $m['id'],
        'role'       => $m['role'],
        'content'    => $m['content'],
        'display'    => $m['display'],
        'created_at' => $m['created_at'],
    ], $stmt->fetchAll()),
]);
