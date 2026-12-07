-- Adds users.fcm_token for direct chat push notifications. Idempotent.
SET @has_tok := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'fcm_token');
SET @ddl := IF(@has_tok = 0,
    'ALTER TABLE users ADD COLUMN fcm_token VARCHAR(300) NULL AFTER is_public',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
