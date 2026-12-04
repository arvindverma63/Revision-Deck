<?php
require_once __DIR__ . '/../vendor/autoload.php';

use Kreait\Firebase\Factory;

function getFirebaseAuth(): \Kreait\Firebase\Auth {
    static $auth = null;
    if ($auth !== null) return $auth;

    $factory = (new Factory)
        ->withServiceAccount($_ENV['FIREBASE_CREDENTIALS'])
        ->withProjectId($_ENV['FIREBASE_PROJECT_ID']);
    $auth = $factory->createAuth();
    return $auth;
}
