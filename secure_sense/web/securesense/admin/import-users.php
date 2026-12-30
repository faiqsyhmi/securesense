<?php
/** Token-protected bulk import: POST {"users": [...]} with an X-Import-Token header. */
require_once __DIR__ . '/../firebase.php';
header('Content-Type: application/json');

function respond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body);
    exit;
}

$token = config('IMPORT_TOKEN');
if ($token === '' || !hash_equals($token, $_SERVER['HTTP_X_IMPORT_TOKEN'] ?? '')) {
    respond(403, ['success' => false, 'error' => 'Forbidden']);
}
if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    respond(405, ['success' => false, 'error' => 'Method not allowed']);
}
$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data['users'] ?? null)) {
    respond(400, ['success' => false, 'error' => 'Expected JSON with a "users" array']);
}
try {
    respond(200, ['success' => true] + importUsers(getDbConnection(), $data['users'], 'user_export'));
} catch (PDOException $e) {
    error_log('Import users error: ' . $e->getMessage());
    respond(500, ['success' => false, 'error' => 'Database error']);
}
