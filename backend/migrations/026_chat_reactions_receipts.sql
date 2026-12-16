-- WhatsApp-style chat extras: message reactions, seen ticks (DMs and groups) and last seen. Idempotent.

-- Last seen (UTC) and the privacy switch for it.
SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'last_seen_at');
SET @ddl := IF(@has = 0, 'ALTER TABLE users ADD COLUMN last_seen_at DATETIME NULL', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'show_last_seen');
SET @ddl := IF(@has = 0, 'ALTER TABLE users ADD COLUMN show_last_seen TINYINT(1) NOT NULL DEFAULT 1', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- DM receipts (UTC). Messages sent before this feature count as read, so they don't show a single tick forever.
SET @had_dm := (SELECT COUNT(*) FROM information_schema.columns
                WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'read_at');
SET @ddl := IF(@had_dm = 0,
    'ALTER TABLE direct_messages ADD COLUMN delivered_at DATETIME NULL, ADD COLUMN read_at DATETIME NULL',
    'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;
SET @ddl := IF(@had_dm = 0,
    'UPDATE direct_messages SET delivered_at = created_at, read_at = created_at',
    'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- Group receipts: how far each member has received / read. A row is created when someone joins
-- (starting at the latest message), so messages from before they joined never wait for them.
CREATE TABLE IF NOT EXISTS group_reads (
    group_id          INT          NOT NULL,
    user_id           VARCHAR(128) NOT NULL,
    last_delivered_id INT          NOT NULL DEFAULT 0,
    last_read_id      INT          NOT NULL DEFAULT 0,
    delivered_at      DATETIME     NULL,
    read_at           DATETIME     NULL,
    PRIMARY KEY (group_id, user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Existing members start as having read everything so far (only inserts missing rows).
INSERT IGNORE INTO group_reads (group_id, user_id, last_delivered_id, last_read_id, delivered_at, read_at)
SELECT m.group_id, m.user_id,
       COALESCE((SELECT MAX(id) FROM group_messages gm WHERE gm.group_id = m.group_id), 0),
       COALESCE((SELECT MAX(id) FROM group_messages gm WHERE gm.group_id = m.group_id), 0),
       UTC_TIMESTAMP(), UTC_TIMESTAMP()
FROM group_members m;

-- One reaction per person per message (kind = 'group' or 'dm').
CREATE TABLE IF NOT EXISTS message_reactions (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    kind       VARCHAR(8)   NOT NULL,
    message_id INT          NOT NULL,
    user_id    VARCHAR(128) NOT NULL,
    emoji      VARCHAR(32)  NOT NULL,
    created_at DATETIME     NOT NULL,
    UNIQUE KEY uniq_reaction (kind, message_id, user_id),
    KEY idx_reaction_msg (kind, message_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
