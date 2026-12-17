-- Forwarded messages: keep the original author's name ("Forwarded from Riya"). Idempotent.
SET @has_gf := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'forwarded_from');
SET @ddl := IF(@has_gf = 0,
    'ALTER TABLE group_messages ADD COLUMN forwarded_from VARCHAR(120) NULL AFTER media_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_df := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'forwarded_from');
SET @ddl := IF(@has_df = 0,
    'ALTER TABLE direct_messages ADD COLUMN forwarded_from VARCHAR(120) NULL AFTER media_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
