-- Adds users.is_pro and daily AI usage tracking table ai_usage_daily. Idempotent.
SET @has_pro := (SELECT COUNT(*) FROM information_schema.columns
                 WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'is_pro');
SET @ddl := IF(@has_pro = 0,
    'ALTER TABLE users ADD COLUMN is_pro TINYINT(1) NOT NULL DEFAULT 0 AFTER fcm_token',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS ai_usage_daily (
    user_id    VARCHAR(36) NOT NULL,
    usage_date DATE        NOT NULL,
    chat_used  INT         NOT NULL DEFAULT 0,
    deck_used  INT         NOT NULL DEFAULT 0,
    quiz_used  INT         NOT NULL DEFAULT 0,
    total_used INT         NOT NULL DEFAULT 0,
    updated_at TIMESTAMP   DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, usage_date)
);
