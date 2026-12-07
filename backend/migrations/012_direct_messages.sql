-- 1-on-1 direct messages between study partners (any field or match state).
-- Idempotent: safe to run on every deploy. created_at is stored in UTC.
CREATE TABLE IF NOT EXISTS direct_messages (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    sender_id   VARCHAR(36)  NOT NULL,
    receiver_id VARCHAR(36)  NOT NULL,
    message     TEXT         NOT NULL,
    image_url   VARCHAR(500) NULL,
    created_at  DATETIME     NOT NULL,
    INDEX idx_dm_pair (sender_id, receiver_id, id),
    INDEX idx_dm_recv (receiver_id, sender_id, id)
);
