-- Adds notifications.actor_id: the user who caused it (connect requests etc.). Idempotent.
SET @has_actor := (SELECT COUNT(*) FROM information_schema.columns
                   WHERE table_schema = DATABASE() AND table_name = 'notifications' AND column_name = 'actor_id');
SET @ddl := IF(@has_actor = 0,
    'ALTER TABLE notifications ADD COLUMN actor_id VARCHAR(36) NULL AFTER deck_id',
    'SELECT 1');
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- Backfill: pending connect requests sent before notifications existed.
INSERT INTO notifications (user_id, type, title, body, actor_id, created_at)
SELECT m.matched_user_id, 'connect_request',
       LEFT(CONCAT(COALESCE(NULLIF(TRIM(u.name), ''), 'A student'), ' wants to connect'), 200),
       CONCAT(IF(COALESCE(u.exam, '') <> '', CONCAT('Preparing for ', u.exam, ' · '), ''),
              'Accept to chat and study together.'),
       m.user_id, UTC_TIMESTAMP()
FROM matches m
JOIN users u ON u.id = m.user_id
WHERE m.status = 'pending'
  AND NOT EXISTS (SELECT 1 FROM notifications n
                  WHERE n.user_id = m.matched_user_id AND n.type = 'connect_request' AND n.actor_id = m.user_id);
