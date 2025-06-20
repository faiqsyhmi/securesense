<?php
define('DB_HOST', 'localhost');
define('DB_NAME', 'secure_sense');
define('DB_USER', 'root');
define('DB_PASS', '');
define('DB_CHARSET', 'utf8mb4');

function getDbConnection() {
    try {
        $dsn = "mysql:host=".DB_HOST.";dbname=".DB_NAME.";charset=".DB_CHARSET;
        $options = [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES   => false,
            PDO::ATTR_PERSISTENT         => false
        ];
        
        $conn = new PDO($dsn, DB_USER, DB_PASS, $options);
        return $conn;
    } catch(PDOException $e) {
        error_log("[DB ERROR] ".date('Y-m-d H:i:s')." - ".$e->getMessage());
        die("System maintenance in progress. Please try again later.");
    }
}

// Create admin credentials table if not exists
function initializeDatabase() {
    try {
        $conn = getDbConnection();
        
        // Create admin table if not exists
        $conn->exec("CREATE TABLE IF NOT EXISTS admins (
            id INT AUTO_INCREMENT PRIMARY KEY,
            username VARCHAR(50) NOT NULL UNIQUE,
            password_hash VARCHAR(255) NOT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )");
        
        // Create users table if not exists
        $conn->exec("CREATE TABLE IF NOT EXISTS users (
            id INT AUTO_INCREMENT PRIMARY KEY,
            uid VARCHAR(50) NOT NULL UNIQUE,
            name VARCHAR(100),
            email VARCHAR(100),
            phone_number VARCHAR(20),
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        )");
        
        // Add default admin if none exists
        $stmt = $conn->query("SELECT COUNT(*) FROM admins");
        if ($stmt->fetchColumn() == 0) {
            $defaultUsername = 'admin';
            $defaultPassword = password_hash('SecureSense@123', PASSWORD_DEFAULT);
            $conn->prepare("INSERT INTO admins (username, password_hash) VALUES (?, ?)")
                 ->execute([$defaultUsername, $defaultPassword]);
        }
        
    } catch(PDOException $e) {
        error_log("[INIT DB ERROR] ".$e->getMessage());
    }
}

// Call initialization (run once)
initializeDatabase();
?>