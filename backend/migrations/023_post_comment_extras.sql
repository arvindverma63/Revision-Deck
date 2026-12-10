-- Threads comments: replies (parent_id), photos (image_url) and likes. Idempotent.
SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'post_comments' AND column_name = 'parent_id');
SET @ddl := IF(@has = 0, 'ALTER TABLE post_comments ADD COLUMN parent_id INT NULL AFTER post_id', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'post_comments' AND column_name = 'image_url');
SET @ddl := IF(@has = 0, 'ALTER TABLE post_comments ADD COLUMN image_url VARCHAR(500) NULL AFTER body', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

SET @has := (SELECT COUNT(*) FROM information_schema.columns
             WHERE table_schema = DATABASE() AND table_name = 'post_comments' AND column_name = 'like_count');
SET @ddl := IF(@has = 0, 'ALTER TABLE post_comments ADD COLUMN like_count INT NOT NULL DEFAULT 0 AFTER image_url', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS post_comment_likes (
    comment_id INT          NOT NULL,
    user_id    VARCHAR(128) NOT NULL,
    created_at DATETIME     NOT NULL,
    PRIMARY KEY (comment_id, user_id),
    KEY idx_post_comment_likes_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
