-- Retaking a submitted mock test makes a new attempt with the same questions (shuffled).
-- retake_of points at the original test; retakes don't count against the mock-test allowance. Idempotent.
SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'mock_tests' AND column_name = 'retake_of');
SET @ddl := IF(@has = 0, 'ALTER TABLE mock_tests ADD COLUMN retake_of INT NULL', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;
