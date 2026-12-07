-- Group chat messages stored in MySQL (FCM used for realtime push notifications).
-- Idempotent: safe to run on every deploy. created_at is stored in UTC.
CREATE TABLE IF NOT EXISTS group_messages (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    group_id   INT          NOT NULL,
    user_id    VARCHAR(36)  NOT NULL,
    user_name  VARCHAR(100) NOT NULL DEFAULT 'Student',
    message    TEXT         NOT NULL,
    created_at DATETIME     NOT NULL,
    INDEX idx_gm_group_id (group_id, id)
);
