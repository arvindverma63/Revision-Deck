-- Scheduled AI decks + in-app notifications. Idempotent: safe to run on every deploy.
-- All DATETIME columns are stored in UTC (written with UTC_TIMESTAMP()).
CREATE TABLE IF NOT EXISTS deck_schedules (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    user_id      VARCHAR(36)  NOT NULL,
    topic        VARCHAR(200) NOT NULL,
    exam         VARCHAR(50)  NOT NULL DEFAULT '',
    notes        TEXT,
    quantity     TINYINT      NOT NULL DEFAULT 10,
    level        ENUM('easy','medium','hard','mixed') NOT NULL DEFAULT 'medium',
    frequency    ENUM('daily','weekly') NOT NULL DEFAULT 'daily',
    local_time   VARCHAR(5)   NOT NULL DEFAULT '19:00',
    weekday      TINYINT      NULL,
    next_run_at  DATETIME     NOT NULL,
    last_run_at  DATETIME     NULL,
    last_deck_id INT          NULL,
    active       TINYINT(1)   NOT NULL DEFAULT 1,
    created_at   DATETIME     NOT NULL,
    INDEX idx_sched_due (active, next_run_at),
    INDEX idx_sched_user (user_id)
);

CREATE TABLE IF NOT EXISTS notifications (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36)  NOT NULL,
    type       VARCHAR(30)  NOT NULL DEFAULT 'info',
    title      VARCHAR(200) NOT NULL,
    body       VARCHAR(500) NOT NULL DEFAULT '',
    deck_id    INT          NULL,
    is_read    TINYINT(1)   NOT NULL DEFAULT 0,
    created_at DATETIME     NOT NULL,
    INDEX idx_notif_user (user_id, is_read, created_at)
);
