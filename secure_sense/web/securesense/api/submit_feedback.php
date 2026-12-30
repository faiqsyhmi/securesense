<?php
/** Store feedback from a signed-in app user (Authorization: Bearer <Firebase ID token>). */
require_once __DIR__ . '/../firebase.php';
header('Content-Type: application/json');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

function respond(int $status, bool $success, string $message, array $extra = []): void
{
    http_response_code($status);
    echo json_encode(['success' => $success, 'message' => $message] + $extra);
    exit;
}

/** Trimmed string field, cut to the column width without splitting a UTF-8 character. */
function field(array $input, string $key, int $max): string
{
    $value = is_scalar($input[$key] ?? null) ? trim((string) $input[$key]) : '';
    return preg_match('/^.{0,' . $max . '}/us', $value, $m) ? $m[0] : '';
}

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    exit;
}
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    respond(405, false, 'Method not allowed');
}

// Apache strips Authorization under CGI; .htaccess passes it on as REDIRECT_*.
$auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
if (!preg_match('/^Bearer (\S+)$/', $auth, $m)) {
    respond(401, false, 'Please sign in to send feedback');
}
try {
    $uid = verifyFirebaseIdToken($m[1]);
} catch (RuntimeException $e) {
    error_log('Feedback auth error: ' . $e->getMessage());
    respond(503, false, 'Feedback is temporarily unavailable. Please try again later.');
}
if ($uid === null) {
    respond(401, false, 'Please sign in again to send feedback');
}

$input = json_decode(file_get_contents('php://input'), true);
if (!is_array($input)) {
    respond(400, false, 'Invalid JSON input');
}
$message = field($input, 'message', 501);
if ($message === '') {
    respond(400, false, 'Feedback message is required');
}
if (preg_match('/^.{501}/us', $message)) {
    respond(400, false, 'Feedback message is too long (max 500 characters)');
}
$types = ['general', 'bug_report', 'feature_request', 'complaint', 'compliment'];
$moods = ['happy', 'unhappy', 'confused', 'neutral'];
$type = in_array($input['feedback_type'] ?? '', $types, true) ? $input['feedback_type'] : 'general';
$mood = in_array($input['mood'] ?? '', $moods, true) ? $input['mood'] : 'neutral';
$rating = filter_var($input['rating'] ?? null, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1, 'max_range' => 5]]) ?: 3;

try {
    // Stored raw; the admin pages escape on output.
    $conn = getDbConnection();
    $conn->prepare('INSERT INTO feedback
            (user_id, user_name, user_email, user_phone, feedback_type, mood, rating, message)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)')
         ->execute([
             $uid,
             field($input, 'user_name', 255) ?: 'Anonymous User',
             field($input, 'user_email', 255),
             field($input, 'user_phone', 50),
             $type, $mood, $rating, $message,
         ]);
    respond(200, true, 'Thank you for your feedback!', ['feedback_id' => (int) $conn->lastInsertId()]);
} catch (PDOException $e) {
    error_log('Feedback error: ' . $e->getMessage());
    respond(500, false, 'Could not save your feedback. Please try again later.');
}
