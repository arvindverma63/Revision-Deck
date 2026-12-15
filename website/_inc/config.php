<?php
// ---- Website settings: edit these when ready. ----
define(
    'SITE_URL',
    (!empty($_SERVER['HTTP_HOST']) && str_contains((string) $_SERVER['HTTP_HOST'], 'fakepicker.com'))
        ? 'https://revision.fakepicker.com'
        : 'https://revisiondeck.in'
);
const DOWNLOAD_URL  = '';   // Google Play or APK link. Empty = "Coming soon" on the Download page.
const SUPPORT_EMAIL = '';   // Public support email. Empty = email lines are hidden (the contact form still works).
