-- Adds a card language to deck schedules. Idempotent on MySQL and MariaDB.
SET @has_col := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'deck_schedules' AND column_name = 'language');
SET @ddl := IF(@has_col = 0,
    'ALTER TABLE deck_schedules ADD COLUMN language VARCHAR(10) NOT NULL DEFAULT ''english'' AFTER level',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
