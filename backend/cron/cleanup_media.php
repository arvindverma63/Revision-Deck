<?php
// Optional server cron: deletes chat videos/files older than 2 days from uploads/media/.
// (Uploads already do this as they go; the cron just keeps disk use tight on quiet days.)
// Hostinger hPanel → Advanced → Cron Jobs, every hour:
//   /usr/bin/php /home/u527601478/domains/fakepicker.com/public_html/revision/backend/cron/cleanup_media.php
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../utils/chat_media.php';

$total = 0;
do {
    $n = cleanupExpiredChatMedia(getDB(), 500);
    $total += $n;
} while ($n === 500);
echo gmdate('c') . " removed $total expired chat file(s)\n";
