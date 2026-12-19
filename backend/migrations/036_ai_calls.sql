-- One row per AI provider call (tokens, model, which feature asked, success), plus the latest rate-limit numbers
-- Groq reports in its response headers. Powers the admin "AI usage" page. Idempotent.
CREATE TABLE IF NOT EXISTS ai_calls (
    id                BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    created_at        DATETIME        NOT NULL,
    provider          VARCHAR(16)     NOT NULL,
    model             VARCHAR(80)     NOT NULL,
    feature           VARCHAR(60)     NOT NULL DEFAULT '',
    ok                TINYINT(1)      NOT NULL DEFAULT 1,
    prompt_tokens     INT UNSIGNED    NOT NULL DEFAULT 0,
    completion_tokens INT UNSIGNED    NOT NULL DEFAULT 0,
    total_tokens      INT UNSIGNED    NOT NULL DEFAULT 0,
    ms                INT UNSIGNED    NOT NULL DEFAULT 0,
    error             VARCHAR(255)    NULL,
    INDEX idx_ai_calls_time (created_at),
    INDEX idx_ai_calls_model (model, created_at)
);

CREATE TABLE IF NOT EXISTS ai_provider_limits (
    model              VARCHAR(80)  NOT NULL PRIMARY KEY,
    provider           VARCHAR(16)  NOT NULL,
    limit_requests     INT          NULL,
    remaining_requests INT          NULL,
    reset_requests     VARCHAR(32)  NULL,
    limit_tokens       INT          NULL,
    remaining_tokens   INT          NULL,
    reset_tokens       VARCHAR(32)  NULL,
    updated_at         DATETIME     NOT NULL
);
