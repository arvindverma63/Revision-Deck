-- WhatsApp-style "reply to a message" for group chats and direct messages. Idempotent.
SET @has_g := (SELECT COUNT(*) FROM information_schema.columns
               WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'reply_to_id');
SET @ddl := IF(@has_g = 0,
    'ALTER TABLE group_messages ADD COLUMN reply_to_id INT NULL AFTER poll_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_d := (SELECT COUNT(*) FROM information_schema.columns
               WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'reply_to_id');
SET @ddl := IF(@has_d = 0,
    'ALTER TABLE direct_messages ADD COLUMN reply_to_id INT NULL AFTER image_url',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
