<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/deckgen.php';

$uid = authenticate();

// Catch-up generation when the app opens (works even without a server cron job).
$generated = runDueSchedules(getDB(), $uid, 2);

sendSuccess(['generated' => $generated]);
