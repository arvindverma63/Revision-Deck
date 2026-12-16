-- Group message edit + "delete for me", and live typing for DMs and groups. Idempotent.
SET @has_ed := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'edited_at');
SET @ddl := IF(@has_ed = 0,
    'ALTER TABLE group_messages ADD COLUMN edited_at DATETIME NULL AFTER created_at',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS group_message_hides (
    user_id    VARCHAR(128) NOT NULL,
    message_id INT          NOT NULL,
    group_id   INT          NOT NULL,
    PRIMARY KEY (user_id, message_id),
    KEY idx_gmh_group (group_id, user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- One row per person currently typing in a chat; rows expire on their own (typing_until).
-- chat_key: "g:<group_id>" or "d:<uidA>:<uidB>" (sorted).
CREATE TABLE IF NOT EXISTS chat_typing (
    chat_key     VARCHAR(300) NOT NULL,
    user_id      VARCHAR(128) NOT NULL,
    user_name    VARCHAR(100) NOT NULL DEFAULT '',
    typing_until DATETIME     NOT NULL,
    PRIMARY KEY (chat_key, user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
