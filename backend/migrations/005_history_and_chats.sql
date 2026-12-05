-- Practice history + saved topic-wise AI chats. Idempotent. DATETIMEs are UTC.
CREATE TABLE IF NOT EXISTS practice_sessions (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    user_id      VARCHAR(36) NOT NULL,
    deck_id      INT         NOT NULL,
    known        INT         NOT NULL DEFAULT 0,
    total        INT         NOT NULL DEFAULT 0,
    duration_sec INT         NOT NULL DEFAULT 0,
    review_round TINYINT(1)  NOT NULL DEFAULT 0,
    created_at   DATETIME    NOT NULL,
    INDEX idx_ps_user (user_id, created_at),
    INDEX idx_ps_deck (deck_id, user_id)
);

CREATE TABLE IF NOT EXISTS ai_chats (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36)  NOT NULL,
    topic      VARCHAR(200) NOT NULL,
    exam       VARCHAR(50)  NOT NULL DEFAULT '',
    created_at DATETIME     NOT NULL,
    updated_at DATETIME     NOT NULL,
    INDEX idx_chat_user (user_id, updated_at)
);

CREATE TABLE IF NOT EXISTS ai_messages (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    chat_id    INT          NOT NULL,
    role       ENUM('user','assistant') NOT NULL,
    content    MEDIUMTEXT   NOT NULL,
    display    VARCHAR(300) NULL,
    created_at DATETIME     NOT NULL,
    INDEX idx_msg_chat (chat_id, id)
);
