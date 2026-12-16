-- AI practice question papers (Pro): the spec the student chose and the generated questions,
-- so a paper can be downloaded again later.
CREATE TABLE IF NOT EXISTS question_papers (
    id             INT AUTO_INCREMENT PRIMARY KEY,
    user_id        VARCHAR(128) NOT NULL,
    title          VARCHAR(150) NOT NULL,
    exam           VARCHAR(60)  NOT NULL DEFAULT '',
    spec           TEXT         NOT NULL,
    questions      MEDIUMTEXT   NOT NULL,
    question_count INT          NOT NULL DEFAULT 0,
    created_at     DATETIME     NOT NULL,
    KEY idx_qp_user (user_id, id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
