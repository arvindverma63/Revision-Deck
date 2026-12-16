-- Admin can block an account: it can no longer use the app and is hidden from other people
-- (partner search and suggestions, stories, Threads feed). Idempotent.
SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'blocked_at');
SET @ddl := IF(@has = 0,
    'ALTER TABLE users ADD COLUMN blocked_at DATETIME NULL, ADD COLUMN blocked_reason VARCHAR(255) NULL',
    'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;
