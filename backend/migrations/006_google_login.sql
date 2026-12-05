-- Google sign-in: users may have an email and no phone. Idempotent on MySQL and MariaDB.
SET @has_col := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'email');
SET @ddl := IF(@has_col = 0,
    'ALTER TABLE users ADD COLUMN email VARCHAR(190) NULL AFTER phone',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- phone becomes optional (UNIQUE still allows many NULLs).
SET @phone_required := (SELECT COUNT(*) FROM information_schema.columns
                        WHERE table_schema = DATABASE() AND table_name = 'users'
                          AND column_name = 'phone' AND is_nullable = 'NO');
SET @ddl := IF(@phone_required > 0,
    'ALTER TABLE users MODIFY phone VARCHAR(15) NULL',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
