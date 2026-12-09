-- Website contact form messages, read in the admin Inbox. Idempotent.
CREATE TABLE IF NOT EXISTS contact_messages (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    email      VARCHAR(190) NOT NULL,
    topic      VARCHAR(30)  NOT NULL DEFAULT 'general',
    message    TEXT         NOT NULL,
    ip_hash    CHAR(64)     NOT NULL,
    status     ENUM('new','read','resolved') NOT NULL DEFAULT 'new',
    created_at DATETIME     NOT NULL,
    INDEX idx_contact_status (status, created_at),
    INDEX idx_contact_ip (ip_hash, created_at)
);
