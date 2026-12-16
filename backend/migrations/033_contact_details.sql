-- Contact form: optional phone, the page and device it was sent from, and an internal admin note. Idempotent.
SET @c := (SELECT COUNT(*) FROM information_schema.columns
           WHERE table_schema = DATABASE() AND table_name = 'contact_messages' AND column_name = 'phone');
SET @ddl := IF(@c = 0,
    'ALTER TABLE contact_messages
       ADD COLUMN phone      VARCHAR(30)  NULL AFTER email,
       ADD COLUMN page       VARCHAR(160) NULL AFTER message,
       ADD COLUMN user_agent VARCHAR(255) NULL AFTER page,
       ADD COLUMN admin_note TEXT         NULL AFTER status,
       ADD COLUMN updated_at DATETIME     NULL AFTER created_at',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
