-- Study plan setup chosen by the student (weekly topics, daily time, study days, daily quiz, weekly test, ...).
CREATE TABLE IF NOT EXISTS study_plan_settings (
    user_id    VARCHAR(36) NOT NULL PRIMARY KEY,
    settings   TEXT        NOT NULL,
    updated_at DATETIME    NOT NULL
);
