<?php
require_once __DIR__ . '/_inc/layout.php';
http_response_code(404);
page_start(['title' => 'Page not found', 'desc' => 'This page does not exist.', 'path' => '/404', 'noindex' => true]);
page_hero('404', 'This card isn\'t in the deck', 'The page you\'re looking for doesn\'t exist or has moved.',
    '<div class="ctas"><a class="btn btn-primary" href="/">Back to home</a><a class="btn btn-ghost" href="/faq">Read the FAQ</a></div>');
page_end();
