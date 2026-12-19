-- Exam syllabus (AI-generated once per exam, shared), topic notes (shared per language) and each student's
-- AI-customised notes and topic progress. Idempotent.
CREATE TABLE IF NOT EXISTS exam_syllabi (
    exam_key   VARCHAR(80)  NOT NULL PRIMARY KEY,
    exam       VARCHAR(120) NOT NULL,
    syllabus   MEDIUMTEXT   NOT NULL,
    created_at DATETIME     NOT NULL,
    updated_at DATETIME     NOT NULL
);

CREATE TABLE IF NOT EXISTS syllabus_notes (
    exam_key   VARCHAR(80)  NOT NULL,
    topic_key  VARCHAR(160) NOT NULL,
    language   VARCHAR(12)  NOT NULL,
    subject    VARCHAR(120) NOT NULL,
    topic      VARCHAR(200) NOT NULL,
    content    MEDIUMTEXT   NOT NULL,
    created_at DATETIME     NOT NULL,
    PRIMARY KEY (exam_key, topic_key, language)
);

CREATE TABLE IF NOT EXISTS user_topic_notes (
    user_id     VARCHAR(128) NOT NULL,
    exam_key    VARCHAR(80)  NOT NULL,
    topic_key   VARCHAR(160) NOT NULL,
    content     MEDIUMTEXT   NULL,
    instruction VARCHAR(300) NULL,
    done_at     DATETIME     NULL,
    updated_at  DATETIME     NOT NULL,
    PRIMARY KEY (user_id, exam_key, topic_key),
    INDEX idx_utn_user_exam (user_id, exam_key)
);
