-- Small key/value settings the admin panel can change without a deploy (e.g. the daily AI budget). Idempotent.
CREATE TABLE IF NOT EXISTS app_settings (
    k          VARCHAR(60) NOT NULL PRIMARY KEY,
    v          TEXT        NOT NULL,
    updated_at DATETIME    NOT NULL
);
