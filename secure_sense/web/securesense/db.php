<?php
/** Configuration and database access shared by the admin panel and the API. */

function config(string $key, string $default = ''): string
{
    static $file = null;
    if ($file === null) {
        $path = __DIR__ . '/config.local.php';
        $file = is_file($path) ? (array) require $path : [];
    }
    $env = getenv($key);
    return $env !== false ? $env : (string) ($file[$key] ?? $default);
}

/** @throws PDOException when the database is unreachable */
function getDbConnection(): PDO
{
    static $conn = null;
    if ($conn === null) {
        $dsn = sprintf(
            'mysql:host=%s;dbname=%s;charset=utf8mb4',
            config('DB_HOST', 'localhost'),
            config('DB_NAME', 'secure_sense')
        );
        $conn = new PDO($dsn, config('DB_USER', 'root'), config('DB_PASS'), [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
        ]);
    }
    return $conn;
}
