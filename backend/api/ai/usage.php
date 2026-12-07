<?php
require_once __DIR__ . '/../../config/database.php';
require_once __DIR__ . '/../../middleware/auth.php';
require_once __DIR__ . '/../../utils/response.php';
require_once __DIR__ . '/../../utils/ai_quota.php';

$uid = authenticate();
$db  = getDB();

sendSuccess(getAiQuotaStatus($db, $uid));
