-- Telegram-style voting polls & quiz generator for group chat. Idempotent.
SET @has_type := (SELECT COUNT(*) FROM information_schema.columns
                  WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'msg_type');
SET @ddl := IF(@has_type = 0,
    'ALTER TABLE group_messages ADD COLUMN msg_type VARCHAR(20) NOT NULL DEFAULT ''text'' AFTER message',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @has_poll := (SELECT COUNT(*) FROM information_schema.columns
                  WHERE table_schema = DATABASE() AND table_name = 'group_messages' AND column_name = 'poll_id');
SET @ddl := IF(@has_poll = 0,
    'ALTER TABLE group_messages ADD COLUMN poll_id INT NULL AFTER image_url',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS group_polls (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    group_id        INT          NOT NULL,
    created_by      VARCHAR(36)  NOT NULL,
    question        VARCHAR(500) NOT NULL,
    poll_type       ENUM('poll','quiz') NOT NULL DEFAULT 'poll',
    allows_multiple TINYINT(1)   NOT NULL DEFAULT 0,
    correct_option  INT          NULL,
    explanation     TEXT         NULL,
    created_at      DATETIME     NOT NULL,
    INDEX idx_gp_group (group_id)
);

CREATE TABLE IF NOT EXISTS group_poll_options (
    id        INT AUTO_INCREMENT PRIMARY KEY,
    poll_id   INT          NOT NULL,
    opt_index TINYINT      NOT NULL,
    opt_text  VARCHAR(200) NOT NULL,
    INDEX idx_gpo_poll (poll_id, opt_index)
);

CREATE TABLE IF NOT EXISTS group_poll_votes (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    poll_id    INT         NOT NULL,
    user_id    VARCHAR(36) NOT NULL,
    opt_index  TINYINT     NOT NULL,
    created_at DATETIME    NOT NULL,
    UNIQUE KEY uniq_poll_user_opt (poll_id, user_id, opt_index),
    INDEX idx_gpv_poll (poll_id)
);
