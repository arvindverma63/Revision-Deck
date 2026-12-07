-- Adds optional image_url column to group_messages for ImgBB shared images. Idempotent.
SET @has_col := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'image_url');
SET @ddl := IF(@has_col = 0,
    'ALTER TABLE group_messages ADD COLUMN image_url VARCHAR(500) NULL AFTER message',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
