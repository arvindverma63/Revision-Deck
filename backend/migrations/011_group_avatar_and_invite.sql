-- Adds study_groups.avatar_url and study_groups.invite_code for group photos & shareable invite links. Idempotent.
SET @has_av := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'study_groups' AND column_name = 'avatar_url');
SET @ddl := IF(@has_av = 0,
    'ALTER TABLE study_groups ADD COLUMN avatar_url VARCHAR(500) NULL AFTER firestore_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_inv := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'study_groups' AND column_name = 'invite_code');
SET @ddl := IF(@has_inv = 0,
    'ALTER TABLE study_groups ADD COLUMN invite_code VARCHAR(24) NULL AFTER avatar_url',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

UPDATE study_groups
SET invite_code = LOWER(SUBSTRING(SHA2(CONCAT(id, '-', UUID()), 256), 1, 10))
WHERE invite_code IS NULL OR invite_code = '';

SET @has_idx := (SELECT COUNT(*) FROM information_schema.statistics
                 WHERE table_schema = DATABASE() AND table_name = 'study_groups' AND index_name = 'idx_sg_invite');
SET @ddl := IF(@has_idx = 0,
    'CREATE UNIQUE INDEX idx_sg_invite ON study_groups(invite_code)',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
