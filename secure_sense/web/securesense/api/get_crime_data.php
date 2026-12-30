<?php
require_once __DIR__ . '/../db.php';
header('Content-Type: application/json');

try {
    echo json_encode(getDbConnection()
        ->query('SELECT state, district, category, type, date, count FROM crime_data')
        ->fetchAll());
} catch (PDOException $e) {
    error_log('Crime data error: ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(['error' => 'Failed to fetch crime data']);
}
