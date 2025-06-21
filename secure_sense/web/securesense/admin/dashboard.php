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
    
} catch(PDOException $e) {
    error_log("Dashboard error: ".$e->getMessage());
    $dashboardError = "Unable to load dashboard data";
    $usersCount = $activeUsersCount = $crimeDataCount = $totalSyncs = 0;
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
                <div class="stat-icon database">
                    <i class="fas fa-database"></i>
                </div>
                <div class="stat-content">
                    <h3><?= ($usersCount + $crimeDataCount) ?></h3>
                    <p>Total Records</p>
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
                            <small>Add users manually to get started</small>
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
                
                <a href="analytics.php" class="quick-action-card">
                    <div class="action-icon">
                        <i class="fas fa-chart-pie"></i>
                    </div>
                    <h3>Analytics</h3>
                    <p>View detailed analytics and reports</p>
                </a>
                
                <a href="feedback.php" class="quick-action-card">
                    <div class="action-icon">
                        <i class="fas fa-comments"></i>
                    </div>
                    <h3>Feedback</h3>
                    <p>View and manage user feedback</p>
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
        /* Enhanced Dashboard Styles - Dark Blue Theme */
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
            background: #1e293b;
            border: 1px solid #334155;
            padding: 1.5rem;
            border-radius: 12px;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
            display: flex;
            align-items: center;
            gap: 1rem;
            transition: transform 0.3s ease;
        }
        
        .stat-card:hover {
            transform: translateY(-2px);
            background: #2d3748;
        }
        
        .stat-icon {
            width: 60px;
            height: 60px;
            border-radius: 12px;
            display: flex;
            align-items: center;
            justify-content: center;
            background: #3b82f6;
            color: #ffffff;
            font-size: 1.5rem;
        }
        
        .stat-icon.active { background: #10b981; color: #ffffff; }
        .stat-icon.sync { background: #f59e0b; color: #ffffff; }
        .stat-icon.database { background: #8b5cf6; color: #ffffff; }
        
        .stat-content h3 {
            margin: 0;
            font-size: 2rem;
            font-weight: bold;
            color: #ffffff;
        }
        
        .stat-content p {
            margin: 0;
            color: #cbd5e1;
            font-size: 0.9rem;
        }
        
        .stat-content small {
            font-size: 0.75rem;
            color: #94a3b8;
        }
        
        .data-tables {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 2rem;
            margin-bottom: 2rem;
        }
        
        .table-container {
            background: #1e293b;
            border: 1px solid #334155;
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
        }
        
        .table-header {
            display: flex;
            justify-content: space-between;
            align-items: center;
            padding: 1.5rem;
            background: #0f172a;
            border-bottom: 1px solid #334155;
        }
        
        .table-header h2 {
            margin: 0;
            color: #ffffff;
            font-size: 1.1rem;
        }
        
        .table-wrapper table {
            width: 100%;
            border-collapse: collapse;
        }
        
        .table-wrapper thead {
            background: #334155;
        }
        
        .table-wrapper th {
            padding: 1rem;
            text-align: left;
            color: #ffffff;
            font-weight: 600;
            border-bottom: 1px solid #475569;
        }
        
        .table-wrapper td {
            padding: 1rem;
            color: #cbd5e1;
            border-bottom: 1px solid #334155;
        }
        
        .table-wrapper tbody tr:hover {
            background: #2d3748;
        }
        
        .view-all-btn {
            background: #3b82f6;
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
            background: #2563eb;
        }
        
        .no-data {
            text-align: center;
            padding: 3rem 1rem;
            color: #94a3b8;
            background: #1e293b;
        }
        
        .no-data i {
            font-size: 2rem;
            color: #475569;
            margin-bottom: 0.5rem;
        }
        
        .count-badge {
            background: #3b82f6;
            color: #ffffff;
            padding: 0.25rem 0.5rem;
            border-radius: 12px;
            font-size: 0.8rem;
            font-weight: 600;
        }
        
        .quick-actions h2 {
            color: #ffffff;
            margin-bottom: 1.5rem;
        }
        
        .actions-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 1.5rem;
        }
        
        .quick-action-card {
            background: #1e293b;
            border: 1px solid #334155;
            padding: 2rem;
            border-radius: 12px;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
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
            background: #2d3748;
        }
        
        .action-icon {
            width: 60px;
            height: 60px;
            border-radius: 50%;
            background: #3b82f6;
            color: #ffffff;
            display: flex;
            align-items: center;
            justify-content: center;
            font-size: 1.5rem;
            margin: 0 auto 1rem;
        }
        
        .quick-action-card h3 {
            margin: 0 0 0.5rem;
            color: #ffffff;
            font-size: 1.1rem;
        }
        
        .quick-action-card p {
            margin: 0;
            color: #cbd5e1;
            font-size: 0.9rem;
        }
        
        /* Modal Styles */
        .modal {
            display: none;
            position: fixed;
            z-index: 1000;
            left: 0;
            top: 0;
            width: 100%;
            height: 100%;
            background-color: rgba(0,0,0,0.7);
        }
        
        .modal-content {
            background-color: #1e293b;
            border: 1px solid #334155;
            margin: 15% auto;
            padding: 2rem;
            border-radius: 12px;
            width: 90%;
            max-width: 500px;
            color: #ffffff;
        }
        
        .modal-content h2 {
            color: #ffffff;
            margin-top: 0;
        }
        
        .close {
            color: #94a3b8;
            float: right;
            font-size: 28px;
            font-weight: bold;
            cursor: pointer;
        }
        
        .close:hover {
            color: #ffffff;
        }
        
        .form-group label {
            color: #ffffff;
            display: block;
            margin-bottom: 0.5rem;
        }
        
        .form-group input[type="file"] {
            width: 100%;
            padding: 0.75rem;
            background: #334155;
            border: 1px solid #475569;
            border-radius: 6px;
            color: #ffffff;
        }
        
        .hint {
            color: #94a3b8;
            font-size: 0.85rem;
            margin-top: 0.5rem;
        }
        
        .modal-actions {
            display: flex;
            gap: 1rem;
            justify-content: flex-end;
            margin-top: 1rem;
        }
        
        .submit-btn {
            background: #10b981;
            color: white;
            padding: 0.75rem 1.5rem;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
        }
        
        .submit-btn:hover {
            background: #059669;
        }
        
        .cancel-btn {
            background: #6b7280;
            color: white;
            padding: 0.75rem 1.5rem;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
        }
        
        .cancel-btn:hover {
            background: #4b5563;
        }
        
        /* Success/Error Messages */
        .success-message {
            background: #064e3b;
            border: 1px solid #10b981;
            color: #ffffff;
            padding: 1rem;
            border-radius: 8px;
            margin-bottom: 1rem;
        }
        
        .error-message {
            background: #7f1d1d;
            border: 1px solid #ef4444;
            color: #ffffff;
            padding: 1rem;
            border-radius: 8px;
            margin-bottom: 1rem;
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