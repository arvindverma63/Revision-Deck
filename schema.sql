-- RevisionDeck Database Schema
-- Run in phpMyAdmin → revisiondeck database

CREATE TABLE users (
    id          VARCHAR(36)  PRIMARY KEY,          -- Firebase UID
    name        VARCHAR(100),
    phone       VARCHAR(15)  UNIQUE NULL,
    email       VARCHAR(190) NULL,
    exam        VARCHAR(50)  NOT NULL DEFAULT '',
    target_year INT,
    city        VARCHAR(100),
    area        VARCHAR(100),
    lat         DECIMAL(10,8),
    lng         DECIMAL(11,8),
    level       ENUM('beginner','intermediate','serious') DEFAULT 'beginner',
    study_time  ENUM('morning','afternoon','night'),
    study_style ENUM('silent','discussion'),
    streak      INT          DEFAULT 0,
    last_active TIMESTAMP    DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    created_at  TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE decks (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    user_id    VARCHAR(36)  REFERENCES users(id) ON DELETE CASCADE,
    title      VARCHAR(200) NOT NULL,
    exam       VARCHAR(50)  DEFAULT '',
    subject    VARCHAR(100) DEFAULT '',
    is_public  TINYINT(1)   DEFAULT 0,
    card_count INT          DEFAULT 0,
    created_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE cards (
    id         INT AUTO_INCREMENT PRIMARY KEY,
    deck_id    INT          REFERENCES decks(id) ON DELETE CASCADE,
    question   TEXT         NOT NULL,
    answer     TEXT         NOT NULL,
    difficulty ENUM('easy','medium','hard') DEFAULT 'medium',
    created_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE matches (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    user_id         VARCHAR(36) REFERENCES users(id) ON DELETE CASCADE,
    matched_user_id VARCHAR(36) REFERENCES users(id) ON DELETE CASCADE,
    score           INT,
    status          ENUM('pending','accepted','rejected') DEFAULT 'pending',
    created_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_match (user_id, matched_user_id)
);

CREATE TABLE study_groups (
    id           INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(100) NOT NULL,
    exam         VARCHAR(50)  DEFAULT '',
    creator_id   VARCHAR(36)  REFERENCES users(id) ON DELETE SET NULL,
    firestore_id VARCHAR(100),
    streak       INT          DEFAULT 0,
    created_at   TIMESTAMP    DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE group_members (
    id        INT AUTO_INCREMENT PRIMARY KEY,
    group_id  INT          REFERENCES study_groups(id) ON DELETE CASCADE,
    user_id   VARCHAR(36)  REFERENCES users(id)        ON DELETE CASCADE,
    joined_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_member (group_id, user_id)
);

CREATE TABLE checkins (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    user_id       VARCHAR(36)    REFERENCES users(id)        ON DELETE CASCADE,
    group_id      INT            REFERENCES study_groups(id) ON DELETE CASCADE,
    content       TEXT,
    hours_studied DECIMAL(3,1)   DEFAULT 0,
    date          DATE           DEFAULT (CURRENT_DATE),
    created_at    TIMESTAMP      DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY unique_daily_checkin (user_id, group_id, date)
);

-- Indexes for peer matching query performance
CREATE INDEX idx_users_exam        ON users(exam);
CREATE INDEX idx_users_city        ON users(city);
CREATE INDEX idx_users_last_active ON users(last_active);
CREATE INDEX idx_decks_user        ON decks(user_id);
CREATE INDEX idx_decks_public_exam ON decks(is_public, exam);
CREATE INDEX idx_cards_deck        ON cards(deck_id);
CREATE INDEX idx_matches_user      ON matches(user_id);
CREATE INDEX idx_checkins_user     ON checkins(user_id, date);
