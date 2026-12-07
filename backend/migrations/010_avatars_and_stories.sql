-- Adds users.avatar_url and 24h Telegram-style user stories. Idempotent.
SET @has_avatar := (SELECT COUNT(*) FROM information_schema.columns
                    WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'avatar_url');
SET @ddl := IF(@has_avatar = 0,
    'ALTER TABLE users ADD COLUMN avatar_url VARCHAR(500) NULL AFTER name',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS user_stories (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36)  NOT NULL,
    image_url  VARCHAR(500) NOT NULL,
    caption    VARCHAR(300) NULL,
    created_at DATETIME     NOT NULL,
    expires_at DATETIME     NOT NULL,
    INDEX idx_story_exp (expires_at, user_id),
    INDEX idx_story_user (user_id, created_at)
);

CREATE TABLE IF NOT EXISTS story_views (
    story_id  INT         NOT NULL,
    viewer_id VARCHAR(36) NOT NULL,
    viewed_at DATETIME    NOT NULL,
    PRIMARY KEY (story_id, viewer_id)
);
