<?php
// filepath: e:\Projects\flutter\secure_sense\web\securesense\admin\import-users.php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, GET, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Accept, User-Agent');

// Handle preflight requests
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit;
}

// For testing - respond to GET requests
if ($_SERVER['REQUEST_METHOD'] === 'GET') {
    echo json_encode([
        'status' => 'Server is running',
        'timestamp' => date('Y-m-d H:i:s'),
        'php_version' => PHP_VERSION,
        'server' => $_SERVER['SERVER_NAME'] ?? 'localhost',
        'method' => 'GET',
        'endpoint' => 'import-users.php'
    ]);
    exit;
}

require_once '../db.php';

// Log incoming request for debugging
error_log("Import users request received at " . date('Y-m-d H:i:s'));
error_log("Request method: " . $_SERVER['REQUEST_METHOD']);
error_log("Content type: " . ($_SERVER['CONTENT_TYPE'] ?? 'not set'));

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['error' => 'Method not allowed', 'received_method' => $_SERVER['REQUEST_METHOD']]);
    exit;
}

try {
    // Get JSON input
    $input = file_get_contents('php://input');
    error_log("Raw input length: " . strlen($input));
    
    if (empty($input)) {
        http_response_code(400);
        echo json_encode(['error' => 'No data received']);
        exit;
    }
    
    $data = json_decode($input, true);
    
    if (json_last_error() !== JSON_ERROR_NONE) {
        http_response_code(400);
        echo json_encode(['error' => 'Invalid JSON: ' . json_last_error_msg()]);
        exit;
    }
    
    if (!$data || !isset($data['users'])) {
        http_response_code(400);
        echo json_encode(['error' => 'Invalid request data - users array missing']);
        exit;
    }
    
    $users = $data['users'];
    $exportTimestamp = $data['export_timestamp'] ?? date('Y-m-d H:i:s');
    
    error_log("Processing " . count($users) . " users");
    
    $conn = getDbConnection();
    $syncedCount = 0;
    $errorCount = 0;
    $errors = [];
    
    // Check if users table exists and create if needed
    createUsersTableIfNotExists($conn);
    
    // Prepare statement for better performance
    $stmt = $conn->prepare("
        INSERT INTO users (
            uid, name, email, phone_number, account_status, is_active, 
            created_at, updated_at, profile_image_url, emergency_contacts, 
            last_login_at, last_sync_at
        )
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            name = VALUES(name),
            email = VALUES(email),
            phone_number = VALUES(phone_number),
            account_status = VALUES(account_status),
            is_active = VALUES(is_active),
            updated_at = VALUES(updated_at),
            profile_image_url = VALUES(profile_image_url),
            emergency_contacts = VALUES(emergency_contacts),
            last_login_at = VALUES(last_login_at),
            last_sync_at = VALUES(last_sync_at)
    ");
    
    foreach ($users as $index => $user) {
        try {
            // Validate required fields
            if (empty($user['uid'])) {
                $errorCount++;
                $errors[] = "Missing UID for user at index $index";
                continue;
            }
            
            // Format data for MySQL
            $uid = $user['uid'];
            $name = $user['name'] ?? 'Unknown';
            $email = $user['email'] ?? null;
            $phoneNumber = $user['phoneNumber'] ?? null;
            $accountStatus = $user['accountStatus'] ?? 'active';
            $isActive = ($user['isActive'] ?? true) ? 1 : 0;
            $createdAt = formatDateTime($user['createdAt']) ?? date('Y-m-d H:i:s');
            $updatedAt = formatDateTime($user['updatedAt']) ?? date('Y-m-d H:i:s');
            $profileImageUrl = $user['profileImageUrl'] ?? null;
            $emergencyContacts = isset($user['emergencyContacts']) ? 
                json_encode($user['emergencyContacts']) : null;
            $lastLoginAt = formatDateTime($user['lastLoginAt']);
            $lastSyncAt = date('Y-m-d H:i:s');
            
            $stmt->execute([
                $uid, $name, $email, $phoneNumber, $accountStatus, $isActive,
                $createdAt, $updatedAt, $profileImageUrl, $emergencyContacts,
                $lastLoginAt, $lastSyncAt
            ]);
            
            $syncedCount++;
            
        } catch (Exception $e) {
            $errorCount++;
            $errorMsg = "Error syncing user {$user['uid']}: " . $e->getMessage();
            $errors[] = $errorMsg;
            error_log($errorMsg);
        }
    }
    
    // Log the sync operation
    try {
        createSyncLogsTableIfNotExists($conn);
        $logStmt = $conn->prepare("
            INSERT INTO sync_logs (sync_type, total_records, synced_records, error_records, sync_timestamp)
            VALUES ('user_export', ?, ?, ?, ?)
        ");
        $logStmt->execute([count($users), $syncedCount, $errorCount, $exportTimestamp]);
    } catch (Exception $e) {
        // Log table might not exist, continue anyway
        error_log("Sync log error: " . $e->getMessage());
    }
    
    $response = [
        'success' => true,
        'message' => "Sync completed! $syncedCount users synced successfully" . 
                    ($errorCount > 0 ? ", $errorCount errors occurred" : ""),
        'synced' => $syncedCount,
        'errors' => $errorCount,
        'total' => count($users),
        'timestamp' => date('Y-m-d H:i:s')
    ];
    
    if ($errorCount > 0) {
        $response['error_details'] = array_slice($errors, 0, 5); // Limit error details
    }
    
    error_log("Sync completed: $syncedCount synced, $errorCount errors");
    echo json_encode($response);
    
} catch (Exception $e) {
    $errorMsg = "Import users error: " . $e->getMessage();
    error_log($errorMsg);
    http_response_code(500);
    echo json_encode([
        'success' => false,
        'error' => 'Internal server error: ' . $e->getMessage(),
        'timestamp' => date('Y-m-d H:i:s')
    ]);
}

function formatDateTime($dateString) {
    if (empty($dateString)) return null;
    
    try {
        $date = new DateTime($dateString);
        return $date->format('Y-m-d H:i:s');
    } catch (Exception $e) {
        error_log("Date format error: " . $e->getMessage() . " for date: $dateString");
        return null;
    }
}

function getDbConnection() {
    try {
        $host = 'localhost';
        $dbname = 'securesense_db'; // Update with your database name
        $username = 'root'; // Default XAMPP username
        $password = ''; // Default XAMPP password (empty)
        
        $pdo = new PDO("mysql:host=$host;dbname=$dbname;charset=utf8mb4", 
                      $username, $password, [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        ]);
        
        return $pdo;
    } catch (PDOException $e) {
        error_log("Database connection failed: " . $e->getMessage());
        throw new Exception("Database connection failed: " . $e->getMessage());
    }
}

function createUsersTableIfNotExists($conn) {
    try {
        $sql = "CREATE TABLE IF NOT EXISTS users (
            id INT AUTO_INCREMENT PRIMARY KEY,
            uid VARCHAR(255) UNIQUE NOT NULL,
            name VARCHAR(255) NOT NULL,
            email VARCHAR(255),
            phone_number VARCHAR(50),
            account_status VARCHAR(50) DEFAULT 'active',
            is_active BOOLEAN DEFAULT TRUE,
            created_at DATETIME,
            updated_at DATETIME,
            profile_image_url TEXT,
            emergency_contacts JSON,
            last_login_at DATETIME,
            last_sync_at DATETIME,
            INDEX idx_uid (uid),
            INDEX idx_email (email),
            INDEX idx_created_at (created_at)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";
        
        $conn->exec($sql);
    } catch (Exception $e) {
        error_log("Error creating users table: " . $e->getMessage());
    }
}

function createSyncLogsTableIfNotExists($conn) {
    try {
        $sql = "CREATE TABLE IF NOT EXISTS sync_logs (
            id INT AUTO_INCREMENT PRIMARY KEY,
            sync_type VARCHAR(50) NOT NULL,
            total_records INT NOT NULL,
            synced_records INT NOT NULL,
            error_records INT NOT NULL,
            sync_timestamp DATETIME NOT NULL,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            INDEX idx_sync_type (sync_type),
            INDEX idx_sync_timestamp (sync_timestamp)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";
        
        $conn->exec($sql);
    } catch (Exception $e) {
        error_log("Error creating sync_logs table: " . $e->getMessage());
    }
}
?>