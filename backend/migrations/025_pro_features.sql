-- Pro features: per-feature daily allowances, yearly plan, post boosts, mock tests, study plans,
-- daily current-affairs quiz cache. Idempotent: safe to run on every deploy. DATETIMEs are UTC.

-- ai_usage_daily: notes→deck, photo doubts and mock tests get their own counters.
SET @c := (SELECT COUNT(*) FROM information_schema.columns
           WHERE table_schema = DATABASE() AND table_name = 'ai_usage_daily' AND column_name = 'notes_used');
SET @ddl := IF(@c = 0,
    'ALTER TABLE ai_usage_daily ADD COLUMN notes_used INT NOT NULL DEFAULT 0, ADD COLUMN photo_used INT NOT NULL DEFAULT 0, ADD COLUMN mock_used INT NOT NULL DEFAULT 0',
    'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- users.pro_plan: which paid plan is active (monthly | yearly), for display.
SET @c := (SELECT COUNT(*) FROM information_schema.columns
           WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'pro_plan');
SET @ddl := IF(@c = 0, 'ALTER TABLE users ADD COLUMN pro_plan VARCHAR(20) NULL AFTER pro_expires_at', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- posts.boosted_until: a Pro boost pins the post to the top of the feed for 24 hours.
SET @c := (SELECT COUNT(*) FROM information_schema.columns
           WHERE table_schema = DATABASE() AND table_name = 'posts' AND column_name = 'boosted_until');
SET @ddl := IF(@c = 0, 'ALTER TABLE posts ADD COLUMN boosted_until DATETIME NULL, ADD INDEX idx_posts_boost (boosted_until)', 'SELECT 1');
PREPARE stmt FROM @ddl; EXECUTE stmt; DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS post_boosts (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36) NOT NULL,
    post_id    INT         NOT NULL,
    created_at DATETIME    NOT NULL,
    INDEX idx_pb_user (user_id, created_at)
);

-- One row per mock test; the attempt (answers + report) is stored on the same row when submitted.
CREATE TABLE IF NOT EXISTS mock_tests (
    id             INT AUTO_INCREMENT PRIMARY KEY,
    user_id        VARCHAR(36)  NOT NULL,
    exam           VARCHAR(60)  NOT NULL DEFAULT '',
    topic          VARCHAR(200) NOT NULL DEFAULT '',
    questions      MEDIUMTEXT   NOT NULL,
    question_count INT          NOT NULL,
    duration_sec   INT          NOT NULL,
    negative_mark  DECIMAL(4,2) NOT NULL DEFAULT 0,
    status         ENUM('active','submitted') NOT NULL DEFAULT 'active',
    answers        TEXT         NULL,
    score          DECIMAL(7,2) NULL,
    correct        INT          NULL,
    wrong          INT          NULL,
    skipped        INT          NULL,
    time_taken_sec INT          NULL,
    topic_stats    TEXT         NULL,
    created_at     DATETIME     NOT NULL,
    submitted_at   DATETIME     NULL,
    INDEX idx_mock_user (user_id, created_at)
);

CREATE TABLE IF NOT EXISTS study_plans (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36) NOT NULL,
    plan       MEDIUMTEXT  NOT NULL,
    done       TEXT        NULL,
    created_at DATETIME    NOT NULL,
    INDEX idx_sp_user (user_id, created_at)
);

CREATE TABLE IF NOT EXISTS daily_quizzes (
    quiz_date  DATE        NOT NULL,
    exam_key   VARCHAR(20) NOT NULL,
    questions  MEDIUMTEXT  NOT NULL,
    source     VARCHAR(20) NOT NULL DEFAULT 'news',
    created_at DATETIME    NOT NULL,
    PRIMARY KEY (quiz_date, exam_key)
);
