<?php
require_once '../db.php';
session_start();

// Security checks
if (!isset($_SESSION['admin_logged_in']) || 
    $_SESSION['ip_address'] !== $_SERVER['REMOTE_ADDR'] || 
    $_SESSION['user_agent'] !== $_SERVER['HTTP_USER_AGENT']) {
    session_destroy();
    header('Location: index.php');
    exit;
}

// Session timeout (30 minutes)
if (time() - $_SESSION['last_activity'] > 1800) {
    session_destroy();
    header('Location: index.php?timeout=1');
    exit;
}
$_SESSION['last_activity'] = time();

// Handle Firebase sync
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['sync_firebase'])) {
    try {
        // Firebase configuration
        $firebaseConfig = [
            'apiKey' => 'AIzaSyDv4biy_nPm2e_iCi4fKKa3tolEvsL68vE',
            'projectId' => 'sense-a3db3'
        ];
        
        $conn = getDbConnection();
        $syncedCount = 0;
        $errorCount = 0;
        
        // Get users from Firestore using REST API
        $url = "https://firestore.googleapis.com/v1/projects/{$firebaseConfig['projectId']}/databases/(default)/documents/users?key={$firebaseConfig['apiKey']}
        ";
        
        $ch = curl_init();
        curl_setopt_array($ch, [
            CURLOPT_URL => $url,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_HTTPGET => true,
            CURLOPT_TIMEOUT => 30,
            CURLOPT_SSL_VERIFYPEER => false,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json']
        ]);
        
        $response = curl_exec($ch);
        $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        
        if ($httpCode !== 200) {
            throw new Exception("Firebase API Error: HTTP $httpCode");
        }
        
        $data = json_decode($response, true);
        
        if (isset($data['documents']) && !empty($data['documents'])) {
            foreach ($data['documents'] as $doc) {
                try {
                    $uid = basename($doc['name']);
                    $fields = $doc['fields'] ?? [];
                    
                    $name = $fields['name']['stringValue'] ?? 'Unknown User';
                    $email = $fields['email']['stringValue'] ?? null;
                    $phone = $fields['phoneNumber']['stringValue'] ?? null;
                    
                    // Insert/update user in database
                    $stmt = $conn->prepare("
                        INSERT INTO users (uid, name, email, phone_number, is_active, created_at, updated_at, last_sync_at)
                        VALUES (?, ?, ?, ?, 1, NOW(), NOW(), NOW())
                        ON DUPLICATE KEY UPDATE
                            name = VALUES(name),
                            email = VALUES(email),
                            phone_number = VALUES(phone_number),
                            updated_at = VALUES(updated_at),
                            last_sync_at = VALUES(last_sync_at)
                    ");
                    
                    $stmt->execute([$uid, $name, $email, $phone]);
                    $syncedCount++;
                } catch (Exception $e) {
                    $errorCount++;
                    error_log("Error syncing user: " . $e->getMessage());
                }
            }
        }
        
        // Log the sync operation
        $logStmt = $conn->prepare("
            INSERT INTO sync_logs (sync_type, total_records, synced_records, error_records, sync_timestamp)
            VALUES ('firebase_dashboard_sync', ?, ?, ?, NOW())
        ");
        $logStmt->execute([count($data['documents'] ?? []), $syncedCount, $errorCount]);
        
        $successMessage = "Firebase sync completed! $syncedCount users synced successfully.";
        if ($errorCount > 0) {
            $successMessage .= " ($errorCount errors occurred)";
        }
        
    } catch (Exception $e) {
        error_log("Firebase sync error: " . $e->getMessage());
        $errorMessage = "Firebase sync failed: " . $e->getMessage();
    }
}

// Handle CSV file upload
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_FILES['crime_csv'])) {
    try {
        $conn = getDbConnection();
        
        // Check for upload errors
        if ($_FILES['crime_csv']['error'] !== UPLOAD_ERR_OK) {
            throw new Exception("File upload error: " . $_FILES['crime_csv']['error']);
        }
        
        // Validate file type
        $fileType = pathinfo($_FILES['crime_csv']['name'], PATHINFO_EXTENSION);
        if (strtolower($fileType) !== 'csv') {
            throw new Exception("Only CSV files are allowed.");
        }
        
        // Open the uploaded file
        $csvFile = fopen($_FILES['crime_csv']['tmp_name'], 'r');
        if ($csvFile === false) {
            throw new Exception("Failed to open CSV file.");
        }
        
        // Skip header row if needed
        fgetcsv($csvFile);
        
        // Prepare SQL statement
        $stmt = $conn->prepare("INSERT INTO crime_data (state, district, category, type, date, count) VALUES (?, ?, ?, ?, ?, ?)");
        
        $importedRows = 0;
        $skippedRows = 0;
        
        // Read CSV line by line
        while (($row = fgetcsv($csvFile)) !== false) {
            if (empty($row) || count($row) < 6) {
                $skippedRows++;
                continue;
            }
            
            try {
                $state = trim($row[0]);
                $district = trim($row[1]);
                $category = trim($row[2]);
                $type = trim($row[3]);
                $date = date('Y-m-d', strtotime(trim($row[4])));
                $count = (int)trim($row[5]);
                
                if (empty($state) || empty($district) || empty($type) || empty($date) || $count < 0) {
                    $skippedRows++;
                    continue;
                }
                
                $stmt->execute([$state, $district, $category, $type, $date, $count]);
                $importedRows++;
            } catch (Exception $e) {
                $skippedRows++;
                error_log("Error processing CSV row: " . $e->getMessage());
            }
        }
        
        fclose($csvFile);
        
        $successMessage = "CSV imported successfully! $importedRows records added.";
        if ($skippedRows > 0) {
            $successMessage .= " $skippedRows rows skipped due to errors.";
        }
        
    } catch (Exception $e) {
        error_log("CSV import error: " . $e->getMessage());
        $errorMessage = "Failed to import CSV: " . $e->getMessage();
    }
}

// Get stats
try {
    $conn = getDbConnection();
    
    // User statistics
    $usersCount = $conn->query("SELECT COUNT(*) FROM users")->fetchColumn() ?: 0;
    $activeUsersCount = $conn->query("SELECT COUNT(*) FROM users WHERE is_active = 1")->fetchColumn() ?: 0;
    $recentUsers = $conn->query("SELECT name, email, created_at FROM users ORDER BY created_at DESC LIMIT 5")->fetchAll() ?: [];
    
    // Crime data statistics
    $crimeDataCount = $conn->query("SELECT COUNT(*) FROM crime_data")->fetchColumn() ?: 0;
    $recentCrimeData = $conn->query("SELECT state, district, category, type, date, count FROM crime_data ORDER BY date DESC LIMIT 5")->fetchAll() ?: [];
    
    // Sync statistics
    $totalSyncs = $conn->query("SELECT COUNT(*) FROM sync_logs")->fetchColumn() ?: 0;
    $lastSync = $conn->query("SELECT MAX(sync_timestamp) FROM sync_logs")->fetchColumn();
    $firebaseSyncs = $conn->query("SELECT COUNT(*) FROM sync_logs WHERE sync_type LIKE '%firebase%'")->fetchColumn() ?: 0;
    
} catch(PDOException $e) {
    error_log("Dashboard error: ".$e->getMessage());
    $dashboardError = "Unable to load dashboard data";
    $usersCount = $activeUsersCount = $crimeDataCount = $totalSyncs = $firebaseSyncs = 0;
    $recentUsers = $recentCrimeData = [];
    $lastSync = null;
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
    <title>SecureSense Admin Dashboard</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <link rel="stylesheet" href="admin-styles.css">
    <script src="https://kit.fontawesome.com/a076d05399.js" crossorigin="anonymous"></script>
</head>
<body>
    <header class="dashboard-header">
        <h1><i class="fas fa-tachometer-alt"></i> SecureSense Admin Dashboard</h1>
        <div class="header-actions">
            <!-- Firebase Sync Button -->
            <form method="POST" style="display: inline;">
                <button type="submit" name="sync_firebase" class="action-btn firebase-btn" title="Sync users from Firebase">
                    <i class="fab fa-google"></i> Sync Firebase
                </button>
            </form>
            
            <a href="user-management.php" class="action-btn">
                <i class="fas fa-users"></i> Manage Users
            </a>
            
            <form action="logout.php" method="POST" style="display: inline;">
                <button type="submit" class="logout-btn">
                    <i class="fas fa-sign-out-alt"></i> Logout
                </button>
            </form>
        </div>
    </header>

    <main class="dashboard-content">
        <?php if (isset($dashboardError)): ?>
            <div class="error-message">
                <i class="fas fa-exclamation-circle"></i> <?= $dashboardError ?>
            </div>
        <?php endif; ?>
        
        <?php if (isset($successMessage)): ?>
            <div class="success-message">
                <i class="fas fa-check-circle"></i> <?= $successMessage ?>
            </div>
        <?php endif; ?>
        
        <?php if (isset($errorMessage)): ?>
            <div class="error-message">
                <i class="fas fa-exclamation-circle"></i> <?= $errorMessage ?>
            </div>
        <?php endif; ?>

        <!-- Enhanced Statistics Section -->
        <section class="stats-grid">
            <div class="stat-card">
                <div class="stat-icon">
                    <i class="fas fa-users"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $usersCount ?></h3>
                    <p>Total Users</p>
                    <small><?= $activeUsersCount ?> active</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon active">
                    <i class="fas fa-chart-bar"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $crimeDataCount ?></h3>
                    <p>Crime Records</p>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon sync">
                    <i class="fas fa-sync-alt"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $totalSyncs ?></h3>
                    <p>Total Syncs</p>
                    <small><?= $lastSync ? date('M j', strtotime($lastSync)) : 'Never' ?></small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon firebase">
                    <i class="fab fa-google"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $firebaseSyncs ?></h3>
                    <p>Firebase Syncs</p>
                </div>
            </div>
        </section>

        <!-- Data Tables Section -->
        <section class="data-tables">
            <div class="table-container">
                <div class="table-header">
                    <h2><i class="fas fa-users"></i> Recent Users</h2>
                    <a href="user-management.php" class="view-all-btn">View All</a>
                </div>
                <div class="table-wrapper">
                    <?php if (!empty($recentUsers)): ?>
                        <table>
                            <thead>
                                <tr>
                                    <th>Name</th>
                                    <th>Email</th>
                                    <th>Joined</th>
                                </tr>
                            </thead>
                            <tbody>
                                <?php foreach ($recentUsers as $user): ?>
                                    <tr>
                                        <td><?= htmlspecialchars($user['name']) ?></td>
                                        <td><?= htmlspecialchars($user['email'] ?? 'N/A') ?></td>
                                        <td><?= $user['created_at'] ? date('M j, Y', strtotime($user['created_at'])) : 'N/A' ?></td>
                                    </tr>
                                <?php endforeach; ?>
                            </tbody>
                        </table>
                    <?php else: ?>
                        <div class="no-data">
                            <i class="fas fa-users"></i>
                            <p>No users found</p>
                            <small>Sync users from Firebase to get started</small>
                        </div>
                    <?php endif; ?>
                </div>
            </div>

            <div class="table-container">
                <div class="table-header">
                    <h2><i class="fas fa-chart-line"></i> Recent Crime Data</h2>
                    <button id="uploadCsvBtn" class="view-all-btn">
                        <i class="fas fa-upload"></i> Upload CSV
                    </button>
                </div>
                <div class="table-wrapper">
                    <?php if (!empty($recentCrimeData)): ?>
                        <table>
                            <thead>
                                <tr>
                                    <th>State</th>
                                    <th>District</th>
                                    <th>Type</th>
                                    <th>Date</th>
                                    <th>Count</th>
                                </tr>
                            </thead>
                            <tbody>
                                <?php foreach ($recentCrimeData as $crime): ?>
                                    <tr>
                                        <td><?= htmlspecialchars($crime['state']) ?></td>
                                        <td><?= htmlspecialchars($crime['district']) ?></td>
                                        <td><?= htmlspecialchars($crime['type']) ?></td>
                                        <td><?= date('M j, Y', strtotime($crime['date'])) ?></td>
                                        <td><span class="count-badge"><?= $crime['count'] ?></span></td>
                                    </tr>
                                <?php endforeach; ?>
                            </tbody>
                        </table>
                    <?php else: ?>
                        <div class="no-data">
                            <i class="fas fa-chart-bar"></i>
                            <p>No crime data found</p>
                            <small>Upload a CSV file to import crime data</small>
                        </div>
                    <?php endif; ?>
                </div>
            </div>
        </section>

        <!-- Quick Actions Grid -->
        <section class="quick-actions">
            <h2><i class="fas fa-bolt"></i> Quick Actions</h2>
            <div class="actions-grid">
                <a href="user-management.php" class="quick-action-card">
                    <div class="action-icon">
                        <i class="fas fa-user-cog"></i>
                    </div>
                    <h3>Manage Users</h3>
                    <p>View, edit, and manage user accounts</p>
                </a>
                
                <button id="uploadCsvBtnAlt" class="quick-action-card">
                    <div class="action-icon">
                        <i class="fas fa-upload"></i>
                    </div>
                    <h3>Upload Crime Data</h3>
                    <p>Import crime statistics from CSV files</p>
                </button>
                
                <form method="POST" style="display: contents;">
                    <button type="submit" name="sync_firebase" class="quick-action-card firebase-action">
                        <div class="action-icon">
                            <i class="fab fa-google"></i>
                        </div>
                        <h3>Sync Firebase</h3>
                        <p>Sync user data from Firebase Firestore</p>
                    </button>
                </form>
                
                <a href="sync-firebase-users.php" class="quick-action-card">
                    <div class="action-icon">
                        <i class="fas fa-sync-alt"></i>
                    </div>
                    <h3>Sync Logs</h3>
                    <p>View synchronization history and logs</p>
                </a>
            </div>
        </section>

        <!-- Upload CSV Modal -->
        <div id="uploadCsvModal" class="modal">
            <div class="modal-content">
                <span class="close">&times;</span>
                <h2><i class="fas fa-upload"></i> Upload Crime Data CSV</h2>
                <form method="POST" action="dashboard.php" enctype="multipart/form-data">
                    <div class="form-group">
                        <label for="crime_csv">Select CSV File:</label>
                        <input type="file" id="crime_csv" name="crime_csv" accept=".csv" required>
                        <p class="hint">
                            <i class="fas fa-info-circle"></i>
                            CSV format: State, District, Category, Type, Date (YYYY-MM-DD), Count
                        </p>
                    </div>
                    <div class="modal-actions">
                        <button type="submit" class="submit-btn">
                            <i class="fas fa-upload"></i> Upload & Process
                        </button>
                        <button type="button" class="cancel-btn" onclick="document.getElementById('uploadCsvModal').style.display='none'">
                            <i class="fas fa-times"></i> Cancel
                        </button>
                    </div>
                </form>
            </div>
        </div>
    </main>

    <style>
        /* Enhanced Dashboard Styles */
        .header-actions {
            display: flex;
            gap: 0.75rem;
            align-items: center;
        }
        
        .stats-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(200px, 1fr));
            gap: 1.5rem;
            margin-bottom: 2rem;
        }
        
        .stat-card {
            background: white;
            padding: 1.5rem;
            border-radius: 12px;
            box-shadow: 0 2px 10px rgba(0,0,0,0.1);
            display: flex;
            align-items: center;
            gap: 1rem;
            transition: transform 0.3s ease;
        }
        
        .stat-card:hover {
            transform: translateY(-2px);
        }
        
        .stat-icon {
            width: 60px;
            height: 60px;
            border-radius: 12px;
            display: flex;
            align-items: center;
            justify-content: center;
            background: #e3f2fd;
            color: #1976d2;
            font-size: 1.5rem;
        }
        
        .stat-icon.active { background: #e8f5e8; color: #4caf50; }
        .stat-icon.sync { background: #fff3e0; color: #ff9800; }
        .stat-icon.firebase { background: #ffebee; color: #ea4335; }
        
        .stat-content h3 {
            margin: 0;
            font-size: 2rem;
            font-weight: bold;
            color: #333;
        }
        
        .stat-content p {
            margin: 0;
            color: #666;
            font-size: 0.9rem;
        }
        
        .stat-content small {
            font-size: 0.75rem;
            color: #999;
        }
        
        .data-tables {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 2rem;
            margin-bottom: 2rem;
        }
        
        .table-container {
            background: white;
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 2px 10px rgba(0,0,0,0.1);
        }
        
        .table-header {
            display: flex;
            justify-content: space-between;
            align-items: center;
            padding: 1.5rem;
            background: #f8f9fa;
            border-bottom: 1px solid #e0e0e0;
        }
        
        .table-header h2 {
            margin: 0;
            color: #333;
            font-size: 1.1rem;
        }
        
        .view-all-btn {
            background: #1976d2;
            color: white;
            padding: 0.5rem 1rem;
            border-radius: 6px;
            text-decoration: none;
            font-size: 0.85rem;
            border: none;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
        }
        
        .view-all-btn:hover {
            background: #1565c0;
        }
        
        .no-data {
            text-align: center;
            padding: 3rem 1rem;
            color: #666;
        }
        
        .no-data i {
            font-size: 2rem;
            color: #ccc;
            margin-bottom: 0.5rem;
        }
        
        .count-badge {
            background: #e3f2fd;
            color: #1976d2;
            padding: 0.25rem 0.5rem;
            border-radius: 12px;
            font-size: 0.8rem;
            font-weight: 600;
        }
        
        .actions-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 1.5rem;
        }
        
        .quick-action-card {
            background: white;
            padding: 2rem;
            border-radius: 12px;
            box-shadow: 0 2px 10px rgba(0,0,0,0.1);
            text-decoration: none;
            color: inherit;
            border: none;
            cursor: pointer;
            transition: transform 0.3s ease;
            text-align: center;
            width: 100%;
        }
        
        .quick-action-card:hover {
            transform: translateY(-2px);
        }
        
        .quick-action-card.firebase-action {
            background: linear-gradient(135deg, #ffebee 0%, #ffffff 100%);
            border: 2px solid #ea4335;
        }
        
        .action-icon {
            width: 60px;
            height: 60px;
            border-radius: 50%;
            background: #e3f2fd;
            color: #1976d2;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 1.5rem;
            margin: 0 auto 1rem;
        }
        
        .firebase-action .action-icon {
            background: #ffebee;
            color: #ea4335;
        }
        
        .quick-action-card h3 {
            margin: 0 0 0.5rem;
            color: #333;
            font-size: 1.1rem;
        }
        
        .quick-action-card p {
            margin: 0;
            color: #666;
            font-size: 0.9rem;
        }
        
        .firebase-btn {
            background: #ea4335 !important;
            color: white !important;
        }
        
        .firebase-btn:hover {
            background: #d32f2f !important;
        }
        
        .modal-actions {
            display: flex;
            gap: 1rem;
            justify-content: flex-end;
            margin-top: 1rem;
        }
        
        .submit-btn {
            background: #4caf50;
            color: white;
            padding: 0.75rem 1.5rem;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
        }
        
        .cancel-btn {
            background: #666;
            color: white;
            padding: 0.75rem 1.5rem;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
        }
        
        @media (max-width: 768px) {
            .data-tables {
                grid-template-columns: 1fr;
            }
            
            .header-actions {
                flex-direction: column;
                gap: 0.5rem;
                align-items: stretch;
            }
            
            .actions-grid {
                grid-template-columns: 1fr;
            }
        }
    </style>

    <?php include 'footer.php'; ?>

    <script>
        // Modal handling
        const modal = document.getElementById("uploadCsvModal");
        const btn1 = document.getElementById("uploadCsvBtn");
        const btn2 = document.getElementById("uploadCsvBtnAlt");
        const span = document.getElementsByClassName("close")[0];

        [btn1, btn2].forEach(btn => {
            if (btn) {
                btn.onclick = function() {
                    modal.style.display = "block";
                }
            }
        });

        span.onclick = function() {
            modal.style.display = "none";
        }

        window.onclick = function(event) {
            if (event.target == modal) {
                modal.style.display = "none";
            }
        }

        // Auto-hide success/error messages after 5 seconds
        setTimeout(() => {
            const messages = document.querySelectorAll('.success-message, .error-message');
            messages.forEach(msg => {
                msg.style.opacity = '0';
                setTimeout(() => msg.remove(), 300);
            });
        }, 5000);
    </script>
</body>
</html>