-- Adds Telegram-style DM message edit/delete flags and per-partner mute settings. Idempotent.
SET @has_ed := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'edited_at');
SET @ddl := IF(@has_ed = 0,
    'ALTER TABLE direct_messages ADD COLUMN edited_at DATETIME NULL AFTER created_at',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_ds := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'deleted_by_sender');
SET @ddl := IF(@has_ds = 0,
    'ALTER TABLE direct_messages ADD COLUMN deleted_by_sender TINYINT(1) NOT NULL DEFAULT 0 AFTER edited_at',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_dr := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'deleted_by_receiver');
SET @ddl := IF(@has_dr = 0,
    'ALTER TABLE direct_messages ADD COLUMN deleted_by_receiver TINYINT(1) NOT NULL DEFAULT 0 AFTER deleted_by_sender',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS dm_chat_settings (
    user_id    VARCHAR(128) NOT NULL,
    peer_id    VARCHAR(128) NOT NULL,
    muted      TINYINT(1)   NOT NULL DEFAULT 0,
    updated_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, peer_id),
    KEY idx_dm_settings_peer (peer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
