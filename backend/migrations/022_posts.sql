-- Public Threads feed: posts about exams, results, doubts, resources... with likes, comments and reports. Idempotent.
-- status: visible | hidden (auto-hidden after reports or by an admin) | deleted (by its author or an admin).
CREATE TABLE IF NOT EXISTS posts (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    user_id       VARCHAR(128) NOT NULL,
    exam          VARCHAR(60)  NOT NULL DEFAULT '',
    category      VARCHAR(20)  NOT NULL DEFAULT 'general',
    body          TEXT         NOT NULL,
    image_url     VARCHAR(500) NULL,
    like_count    INT          NOT NULL DEFAULT 0,
    comment_count INT          NOT NULL DEFAULT 0,
    status        VARCHAR(12)  NOT NULL DEFAULT 'visible',
    created_at    DATETIME     NOT NULL,
    INDEX idx_posts_feed (status, id),
    INDEX idx_posts_exam (exam, status, id),
    INDEX idx_posts_user (user_id, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS post_likes (
    post_id    INT          NOT NULL,
    user_id    VARCHAR(128) NOT NULL,
    created_at DATETIME     NOT NULL,
    PRIMARY KEY (post_id, user_id),
    KEY idx_post_likes_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS post_comments (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    post_id    INT          NOT NULL,
    user_id    VARCHAR(128) NOT NULL,
    body       TEXT         NOT NULL,
    status     VARCHAR(12)  NOT NULL DEFAULT 'visible',
    created_at DATETIME     NOT NULL,
    INDEX idx_post_comments_post (post_id, id),
    INDEX idx_post_comments_user (user_id, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- comment_id = 0 means the report is about the post itself.
CREATE TABLE IF NOT EXISTS post_reports (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    post_id    INT          NOT NULL,
    comment_id INT          NOT NULL DEFAULT 0,
    user_id    VARCHAR(128) NOT NULL,
    reason     VARCHAR(30)  NOT NULL DEFAULT 'other',
    created_at DATETIME     NOT NULL,
    UNIQUE KEY uq_post_report (post_id, comment_id, user_id),
    KEY idx_post_reports_post (post_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
