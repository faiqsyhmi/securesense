<?php
/**
 * Copy to config.local.php (git-ignored) and adjust.
 * Environment variables with the same names take precedence.
 */
return [
    'DB_HOST' => 'localhost',
    'DB_NAME' => 'secure_sense',
    'DB_USER' => 'root',
    'DB_PASS' => '',

    // Firebase Web API key: used to verify the ID token sent with feedback.
    'FIREBASE_API_KEY' => '',

    // Absolute path to a Firebase service-account JSON key, stored OUTSIDE the
    // web root. Used by "Sync Firebase" in the admin panel.
    'FIREBASE_SERVICE_ACCOUNT' => '',

    // Shared secret for POST admin/import-users.php (X-Import-Token header).
    // Leave empty to keep that endpoint disabled.
    'IMPORT_TOKEN' => '',
];
