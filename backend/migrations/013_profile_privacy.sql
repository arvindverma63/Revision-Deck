-- Adds users.is_public (1 = public/searchable, 0 = private/hidden from search). Idempotent.
SET @has_pub := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'is_public');
SET @ddl := IF(@has_pub = 0,
    'ALTER TABLE users ADD COLUMN is_public TINYINT(1) NOT NULL DEFAULT 1 AFTER streak',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
