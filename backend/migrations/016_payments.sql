-- Razorpay Pro upgrade payment orders. Idempotent.
CREATE TABLE IF NOT EXISTS payments (
    id             INT AUTO_INCREMENT PRIMARY KEY,
    user_id        VARCHAR(36)  NOT NULL,
    order_id       VARCHAR(80)  NOT NULL UNIQUE,
    payment_id     VARCHAR(80)  NULL,
    checkout_token VARCHAR(64)  NOT NULL UNIQUE,
    amount_paise   INT          NOT NULL,
    currency       VARCHAR(10)  NOT NULL DEFAULT 'INR',
    plan           VARCHAR(30)  NOT NULL DEFAULT 'pro',
    status         ENUM('created','paid','failed') NOT NULL DEFAULT 'created',
    created_at     DATETIME     NOT NULL,
    paid_at        DATETIME     NULL,
    INDEX idx_pay_user (user_id, created_at)
);
