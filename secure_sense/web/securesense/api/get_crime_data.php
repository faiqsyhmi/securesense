<?php
require_once '../db.php';
header('Content-Type: application/json');

try {
    $conn = getDbConnection();
    
    $query = "SELECT state, district, category, type, date, count FROM crime_data";
    $stmt = $conn->query($query);
    $crimeData = $stmt->fetchAll(PDO::FETCH_ASSOC);
    
    echo json_encode($crimeData);
} catch(PDOException $e) {
    http_response_code(500);
    echo json_encode(['error' => 'Failed to fetch crime data']);
}