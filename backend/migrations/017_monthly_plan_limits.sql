-- Adds users.pro_expires_at for Monthly Standard plan validity. Idempotent.
SET @has_exp := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'pro_expires_at');
SET @ddl := IF(@has_exp = 0,
    'ALTER TABLE users ADD COLUMN pro_expires_at DATETIME NULL AFTER is_pro',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
