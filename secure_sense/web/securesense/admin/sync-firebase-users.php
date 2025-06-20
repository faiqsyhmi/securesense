<?php
// filepath: e:\Projects\flutter\secure_sense\web\securesense\admin\sync-firebase-users.php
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

// Handle manual sync trigger
if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['trigger_sync'])) {
    $syncMessage = '';
    $syncError = '';
    
    try {
        // Call the import endpoint to trigger sync
        $apiUrl = 'http://localhost/securesense/admin/import-users.php';
        
        // You would typically trigger this from Flutter app
        // This is just a placeholder for manual testing
        $syncMessage = 'Sync should be triggered from the Flutter app using the Admin Export screen.';
        
    } catch (Exception $e) {
        $syncError = 'Sync failed: ' . $e->getMessage();
    }
}

// Get sync logs
try {
    $conn = getDbConnection();
    $logs = $conn->query("
        SELECT * FROM sync_logs 
        WHERE sync_type = 'user_export' 
        ORDER BY created_at DESC 
        LIMIT 10
    ")->fetchAll();
} catch (Exception $e) {
    $logs = [];
    error_log("Error fetching sync logs: " . $e->getMessage());
}
?>

<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Sync Firebase Users | SecureSense Admin</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <link rel="stylesheet" href="admin-styles.css">
    <script src="https://kit.fontawesome.com/a076d05399.js" crossorigin="anonymous"></script>
</head>
<body>
    <header class="dashboard-header">
        <h1>Sync Firebase Users</h1>
        <div class="header-actions">
            <a href="user-management.php" class="secondary-btn">
                <i class="fas fa-users"></i> User Management
            </a>
            <a href="dashboard.php" class="secondary-btn">
                <i class="fas fa-dashboard"></i> Dashboard
            </a>
            <form action="logout.php" method="POST" style="display: inline;">
                <button type="submit" class="logout-btn">
                    <i class="fas fa-sign-out-alt"></i> Logout
                </button>
            </form>
        </div>
    </header>

    <main class="dashboard-content">
        <?php if (isset($syncMessage) && !empty($syncMessage)): ?>
            <div class="success-message"><?= $syncMessage ?></div>
        <?php endif; ?>
        
        <?php if (isset($syncError) && !empty($syncError)): ?>
            <div class="error-message"><?= $syncError ?></div>
        <?php endif; ?>

        <section class="sync-section">
            <div class="sync-card">
                <h2><i class="fas fa-cloud-sync"></i> Firebase User Sync</h2>
                <p>Use the Flutter app's Admin Export screen to sync users from Firebase to MySQL.</p>
                
                <div class="instruction-steps">
                    <h3>How to Sync:</h3>
                    <ol>
                        <li>Open the SecureSense Flutter app</li>
                        <li>Navigate to Settings or Profile</li>
                        <li>Find and tap "Admin Export"</li>
                        <li>Tap "Export All Users to MySQL"</li>
                        <li>Check the results here</li>
                    </ol>
                </div>
                
                <div class="sync-info">
                    <div class="info-card">
                        <i class="fas fa-info-circle"></i>
                        <div>
                            <h4>API Endpoint</h4>
                            <p><code>http://localhost/securesense/admin/import-users.php</code></p>
                        </div>
                    </div>
                    
                    <div class="info-card">
                        <i class="fas fa-mobile-alt"></i>
                        <div>
                            <h4>Flutter Integration</h4>
                            <p>The sync is triggered from the mobile app using the UserExportService.</p>
                        </div>
                    </div>
                </div>
                
                <form method="POST" action="sync-firebase-users.php">
                    <button type="submit" name="trigger_sync" class="action-btn">
                        <i class="fas fa-sync-alt"></i> Test Endpoint
                    </button>
                </form>
                
                <a href="user-management.php" class="secondary-btn">
                    <i class="fas fa-arrow-left"></i> Back to User Management
                </a>
            </div>
        </section>
        
        <!-- Sync Logs Section -->
        <section class="logs-section">
            <h2>Recent Sync Logs</h2>
            <div class="table-wrapper">
                <table>
                    <thead>
                        <tr>
                            <th>Date</th>
                            <th>Total Records</th>
                            <th>Synced</th>
                            <th>Errors</th>
                            <th>Success Rate</th>
                        </tr>
                    </thead>
                    <tbody>
                        <?php if (empty($logs)): ?>
                            <tr>
                                <td colspan="5" class="no-data">No sync logs found. Trigger a sync from the Flutter app.</td>
                            </tr>
                        <?php else: ?>
                            <?php foreach ($logs as $log): ?>
                                <tr>
                                    <td><?= date('M j, Y H:i', strtotime($log['created_at'])) ?></td>
                                    <td><?= $log['total_records'] ?></td>
                                    <td class="success-text"><?= $log['synced_records'] ?></td>
                                    <td class="<?= $log['error_records'] > 0 ? 'error-text' : 'success-text' ?>">
                                        <?= $log['error_records'] ?>
                                    </td>
                                    <td>
                                        <?php 
                                        $successRate = $log['total_records'] > 0 ? 
                                            round(($log['synced_records'] / $log['total_records']) * 100, 1) : 0;
                                        ?>
                                        <span class="<?= $successRate >= 95 ? 'success-text' : ($successRate >= 80 ? 'warning-text' : 'error-text') ?>">
                                            <?= $successRate ?>%
                                        </span>
                                    </td>
                                </tr>
                            <?php endforeach; ?>
                        <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </section>
    </main>

    <style>
        .sync-section {
            max-width: 800px;
            margin: 2rem auto;
        }

        .sync-card {
            background: white;
            padding: 2rem;
            border-radius: 12px;
            box-shadow: 0 4px 6px rgba(0,0,0,0.1);
            margin-bottom: 2rem;
        }

        .instruction-steps {
            background: #f8f9fa;
            padding: 1.5rem;
            border-radius: 8px;
            margin: 1.5rem 0;
        }

        .instruction-steps ol {
            margin: 0.5rem 0 0 1rem;
            padding: 0;
        }

        .instruction-steps li {
            margin: 0.5rem 0;
            color: #495057;
        }

        .sync-info {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 1rem;
            margin: 1.5rem 0;
        }

        .info-card {
            display: flex;
            align-items: center;
            padding: 1rem;
            background: #e3f2fd;
            border-radius: 8px;
            gap: 1rem;
        }

        .info-card i {
            font-size: 1.5rem;
            color: #1976d2;
        }

        .info-card h4 {
            margin: 0 0 0.5rem 0;
            color: #1976d2;
        }

        .info-card p {
            margin: 0;
            font-size: 0.9rem;
            color: #424242;
        }

        .info-card code {
            background: white;
            padding: 0.2rem 0.4rem;
            border-radius: 4px;
            font-size: 0.8rem;
        }

        .logs-section {
            max-width: 1000px;
            margin: 2rem auto;
        }

        .no-data {
            text-align: center;
            color: #666;
            font-style: italic;
            padding: 2rem;
        }

        .success-text { color: #28a745; font-weight: 600; }
        .warning-text { color: #ffc107; font-weight: 600; }
        .error-text { color: #dc3545; font-weight: 600; }

        @media (max-width: 768px) {
            .sync-info {
                grid-template-columns: 1fr;
            }
            
            .header-actions {
                flex-direction: column;
                gap: 0.5rem;
            }
        }
    </style>

    <?php include 'footer.php'; ?>
</body>
</html>