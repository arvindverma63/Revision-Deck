<?php
// Optional server cron: generates scheduled decks for all users before they open the app.
// Hostinger hPanel → Advanced → Cron Jobs, every 15 minutes:
//   /usr/bin/php /home/u527601478/domains/fakepicker.com/public_html/revision/backend/cron/run_schedules.php
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

require_once __DIR__ . '/../config/database.php';
require_once __DIR__ . '/../utils/deckgen.php';

$count = runDueSchedules(getDB(), null, 20);
echo gmdate('c') . " generated $count deck(s)\n";
