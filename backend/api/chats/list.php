<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';

$uid  = authenticate();
$stmt = getDB()->prepare(
    "SELECT c.id, c.topic, c.exam,
            DATE_FORMAT(c.updated_at, '%Y-%m-%dT%H:%i:%sZ') AS updated_at,
            (SELECT COUNT(*) FROM ai_messages m WHERE m.chat_id = c.id) AS message_count,
            (SELECT LEFT(m.content, 160) FROM ai_messages m WHERE m.chat_id = c.id AND m.role = 'assistant'
             ORDER BY m.id DESC LIMIT 1) AS preview
     FROM ai_chats c
     WHERE c.user_id = ?
     ORDER BY c.updated_at DESC
     LIMIT 100"
);
$stmt->execute([$uid]);

sendSuccess(array_map(fn($r) => [
    'id'            => (int) $r['id'],
    'topic'         => $r['topic'],
    'exam'          => $r['exam'],
    'updated_at'    => $r['updated_at'],
    'message_count' => (int) $r['message_count'],
    'preview'       => $r['preview'] ?? '',
], $stmt->fetchAll()));
