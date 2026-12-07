-- Adds deck_boxes table (sharable subject folders for decks) and decks.box_id column. Idempotent.
CREATE TABLE IF NOT EXISTS deck_boxes (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    user_id     VARCHAR(128) NOT NULL,
    name        VARCHAR(150) NOT NULL,
    subject     VARCHAR(100) NOT NULL DEFAULT '',
    exam        VARCHAR(50)  NOT NULL DEFAULT '',
    description VARCHAR(500) NOT NULL DEFAULT '',
    is_public   TINYINT(1)   NOT NULL DEFAULT 0,
    share_code  VARCHAR(24)  NOT NULL,
    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY idx_deck_boxes_share_code (share_code),
    KEY idx_deck_boxes_user (user_id),
    KEY idx_deck_boxes_public (is_public, subject)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @has_box_id := (SELECT COUNT(*) FROM information_schema.columns
                    WHERE table_schema = DATABASE() AND table_name = 'decks' AND column_name = 'box_id');
SET @ddl := IF(@has_box_id = 0,
    'ALTER TABLE decks ADD COLUMN box_id INT NULL AFTER user_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_box_idx := (SELECT COUNT(*) FROM information_schema.statistics
                     WHERE table_schema = DATABASE() AND table_name = 'decks' AND index_name = 'idx_decks_box_id');
SET @ddl := IF(@has_box_idx = 0,
    'CREATE INDEX idx_decks_box_id ON decks(box_id)',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
