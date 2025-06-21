<?php
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type');

// Handle preflight requests
if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}

require_once '../db.php';

// Only allow POST requests
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    http_response_code(405);
    echo json_encode(['success' => false, 'message' => 'Method not allowed']);
    exit();
}

try {
    // Get JSON input
    $input = json_decode(file_get_contents('php://input'), true);
    
    // Log the incoming request for debugging
    error_log("Feedback API called with data: " . json_encode($input));
    
    // Validate input
    if (!$input) {
        throw new Exception('Invalid JSON input');
    }
    
    // Extract data from input
    $userUid = $input['user_id'] ?? null; // This is now Firebase UID
    $userName = $input['user_name'] ?? 'Anonymous User';
    $userEmail = $input['user_email'] ?? '';
    $userPhone = $input['user_phone'] ?? '';
    $feedbackType = $input['feedback_type'] ?? 'general';
    $mood = $input['mood'] ?? 'neutral';
    $rating = $input['rating'] ?? 3;
    $message = $input['message'] ?? '';
    $timestamp = $input['timestamp'] ?? date('Y-m-d H:i:s');
    
    // Validation
    if (empty($userUid)) {
        throw new Exception('User ID is required');
    }
    
    if (empty(trim($message))) {
        throw new Exception('Feedback message is required');
    }
    
    if (strlen($message) > 500) {
        throw new Exception('Feedback message is too long (max 500 characters)');
    }
    
    // Validate rating
    if (!is_numeric($rating) || $rating < 1 || $rating > 5) {
        $rating = 3; // Default to neutral
    }
    
    // Validate feedback type
    $validTypes = ['general', 'bug_report', 'feature_request', 'complaint', 'compliment'];
    if (!in_array($feedbackType, $validTypes)) {
        $feedbackType = 'general';
    }
    
    // Validate mood
    $validMoods = ['happy', 'unhappy', 'confused', 'neutral'];
    if (!in_array($mood, $validMoods)) {
        $mood = 'neutral';
    }
    
    // Sanitize inputs
    $userName = htmlspecialchars(trim($userName));
    $userEmail = htmlspecialchars(trim($userEmail));
    $userPhone = htmlspecialchars(trim($userPhone));
    $feedbackType = htmlspecialchars(trim($feedbackType));
    $mood = htmlspecialchars(trim($mood));
    $message = htmlspecialchars(trim($message));
    
    // Connect to database
    $conn = getDbConnection();
    
    // Create feedback table if it doesn't exist (updated schema)
    $createTableSQL = "
        CREATE TABLE IF NOT EXISTS feedback (
            id INT AUTO_INCREMENT PRIMARY KEY,
            user_id VARCHAR(255) NOT NULL,
            user_name VARCHAR(255) NOT NULL,
            user_email VARCHAR(255),
            user_phone VARCHAR(20),
            feedback_type VARCHAR(50) NOT NULL,
            mood VARCHAR(20) NOT NULL,
            rating INT NOT NULL,
            message TEXT NOT NULL,
            is_read TINYINT(1) DEFAULT 0,
            admin_response TEXT,
            timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            read_at TIMESTAMP NULL,
            responded_at TIMESTAMP NULL,
            INDEX idx_user_id (user_id),
            INDEX idx_feedback_type (feedback_type),
            INDEX idx_is_read (is_read),
            INDEX idx_timestamp (timestamp)
        )
    ";
    $conn->exec($createTableSQL);
    
    // Check if user exists in users table by UID, if not, get from user_id column
    $userStmt = $conn->prepare("SELECT id FROM users WHERE uid = ? OR id = ?");
    $userStmt->execute([$userUid, $userUid]);
    $user = $userStmt->fetch();
    
    // If user doesn't exist and userUid is not numeric, we'll still allow feedback submission
    // This handles the case where Firebase UID doesn't match any local user ID
    
    // Insert feedback with new schema
    $stmt = $conn->prepare("
        INSERT INTO feedback (
            user_id,
            user_name,
            user_email,
            user_phone,
            feedback_type, 
            mood,
            rating, 
            message, 
            is_read,
            timestamp
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, NOW())
    ");
    
    $result = $stmt->execute([
        $userUid,
        $userName,
        $userEmail,
        $userPhone,
        $feedbackType,
        $mood,
        $rating,
        $message
    ]);
    
    if ($result) {
        $feedbackId = $conn->lastInsertId();
        
        // Log successful feedback submission
        error_log("Feedback submitted successfully - ID: $feedbackId, User UID: $userUid, User Name: $userName, Type: $feedbackType, Mood: $mood, Rating: $rating");
        
        echo json_encode([
            'success' => true,
            'message' => 'Thank you for your feedback! We appreciate your input.',
            'feedback_id' => $feedbackId,
            'data' => [
                'user_id' => $userUid,
                'user_name' => $userName,
                'user_email' => $userEmail,
                'feedback_type' => $feedbackType,
                'mood' => $mood,
                'rating' => $rating,
                'submitted_at' => date('Y-m-d H:i:s')
            ]
        ]);
    } else {
        throw new Exception('Failed to submit feedback to database');
    }
    
} catch (PDOException $e) {
    error_log("Database error in submit_feedback.php: " . $e->getMessage());
    http_response_code(500);
    echo json_encode([
        'success' => false,
        'message' => 'Database error occurred. Please try again later.',
        'error_code' => 'DB_ERROR'
    ]);
    
} catch (Exception $e) {
    error_log("Error in submit_feedback.php: " . $e->getMessage());
    http_response_code(400);
    echo json_encode([
        'success' => false,
        'message' => $e->getMessage(),
        'error_code' => 'VALIDATION_ERROR'
    ]);
}
?>