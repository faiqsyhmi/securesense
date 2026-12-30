<?php
/**
 * Create or upgrade the database, then set the admin password.
 *
 *   php database/setup.php                     prompts for the admin password
 *   ADMIN_PASSWORD=... php database/setup.php  non-interactive
 *
 * Safe to re-run: it never drops data.
 */
if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}
require_once __DIR__ . '/../db.php';

$conn = getDbConnection();
foreach (explode(';', preg_replace('/^--.*$/m', '', file_get_contents(__DIR__ . '/schema.sql'))) as $sql) {
    if (trim($sql) !== '') {
        $conn->exec($sql);
    }
}

// Columns that installs created by older versions of db.php are missing.
$existing = $conn->query("SELECT COLUMN_NAME FROM information_schema.COLUMNS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'users'")->fetchAll(PDO::FETCH_COLUMN);
$columns = [
    'account_status'     => "VARCHAR(50) NOT NULL DEFAULT 'active'",
    'is_active'          => 'TINYINT(1) NOT NULL DEFAULT 1',
    'profile_image_url'  => 'TEXT',
    'emergency_contacts' => 'JSON',
    'last_login_at'      => 'DATETIME',
    'last_sync_at'       => 'DATETIME',
];
foreach ($columns as $name => $definition) {
    if (!in_array($name, $existing, true)) {
        $conn->exec("ALTER TABLE users ADD COLUMN $name $definition");
        echo "Added users.$name\n";
    }
}

$password = getenv('ADMIN_PASSWORD');
if ($password === false) {
    echo "New password for 'admin' (min 12 characters, blank to keep the current one): ";
    $password = trim((string) fgets(STDIN));
}
if ($password !== '') {
    if (strlen($password) < 12) {
        fwrite(STDERR, "Password must be at least 12 characters.\n");
        exit(1);
    }
    $conn->prepare("INSERT INTO admins (username, password_hash) VALUES ('admin', ?)
                    ON DUPLICATE KEY UPDATE password_hash = VALUES(password_hash)")
         ->execute([password_hash($password, PASSWORD_DEFAULT)]);
    echo "Admin password set.\n";
}
echo "Database ready.\n";
