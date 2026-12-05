-- Aspirant profile: preparation details used to personalise AI content.
-- Idempotent: safe to run on every deploy.
CREATE TABLE IF NOT EXISTS aspirant_profiles (
    user_id         VARCHAR(36)  PRIMARY KEY,
    branch          VARCHAR(100) NOT NULL DEFAULT '',
    attempt         TINYINT      NOT NULL DEFAULT 1,
    daily_hours     DECIMAL(3,1) NOT NULL DEFAULT 4,
    prep_stage      ENUM('starting','learning','revising','mock_tests') NOT NULL DEFAULT 'learning',
    strong_subjects TEXT,
    weak_subjects   TEXT,
    goal            VARCHAR(200) NOT NULL DEFAULT '',
    language        ENUM('english','hinglish','hindi') NOT NULL DEFAULT 'english',
    updated_at      TIMESTAMP    DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
