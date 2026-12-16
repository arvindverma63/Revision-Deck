-- Chat videos and files (Telegram/WhatsApp style). The file itself lives on the server for 2 days only
-- (uploads/media/, deleted by the cleanup in utils/chat_media.php); phones keep their own copy.
-- The database keeps only the small details below, so expired messages still render. Idempotent.

CREATE TABLE IF NOT EXISTS chat_media (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    token       CHAR(32)     NOT NULL,
    uploader_id VARCHAR(128) NOT NULL,
    kind        VARCHAR(8)   NOT NULL,            -- video | file
    file_name   VARCHAR(255) NOT NULL,
    mime        VARCHAR(128) NOT NULL DEFAULT 'application/octet-stream',
    size_bytes  BIGINT       NOT NULL DEFAULT 0,
    duration_ms INT          NULL,
    width       INT          NULL,
    height      INT          NULL,
    thumb       TEXT         NULL,                -- tiny base64 JPEG preview (a few KB)
    path        VARCHAR(255) NULL,                -- relative to uploads/, NULL once deleted
    created_at  DATETIME     NOT NULL,
    expires_at  DATETIME     NOT NULL,
    UNIQUE KEY uq_chat_media_token (token),
    KEY idx_chat_media_expiry (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'media_id');
SET @ddl := IF(@has = 0, 'ALTER TABLE group_messages ADD COLUMN media_id INT NULL', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'direct_messages' AND column_name = 'media_id');
SET @ddl := IF(@has = 0, 'ALTER TABLE direct_messages ADD COLUMN media_id INT NULL', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;
