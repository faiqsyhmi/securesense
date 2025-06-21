<?php
// filepath: e:\Projects\flutter\secure_sense\web\securesense\admin\user-management.php
require_once '../db.php';
session_start();

// Security checks
if (
    !isset($_SESSION['admin_logged_in']) ||
    $_SESSION['ip_address'] !== $_SERVER['REMOTE_ADDR'] ||
    $_SESSION['user_agent'] !== $_SERVER['HTTP_USER_AGENT']
) {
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

// Handle user actions
$message = '';
$error = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    // Add Firebase sync functionality
    if (isset($_POST['sync_firebase'])) {
        try {
            $syncResult = syncFromFirebase();
            $message = "Firebase sync completed! " . $syncResult['synced'] . " users synced successfully.";
        } catch (Exception $e) {
            $error = "Firebase sync failed: " . $e->getMessage();
        }
    }

    if (isset($_POST['delete_user'])) {
        $userId = $_POST['user_id'];
        try {
            $conn = getDbConnection();
            $stmt = $conn->prepare("DELETE FROM users WHERE id = ?");
            $stmt->execute([$userId]);
            $message = "User deleted successfully";
        } catch (PDOException $e) {
            error_log("Delete user error: " . $e->getMessage());
            $error = "Failed to delete user";
        }
    }

    if (isset($_POST['toggle_status'])) {
        $userId = $_POST['user_id'];
        $newStatus = $_POST['new_status'];
        try {
            $conn = getDbConnection();
            $stmt = $conn->prepare("UPDATE users SET is_active = ? WHERE id = ?");
            $stmt->execute([$newStatus, $userId]);
            $message = "User status updated successfully";
        } catch (PDOException $e) {
            error_log("Update user error: " . $e->getMessage());
            $error = "Failed to update user status";
        }
    }
}

// Add Firebase sync function

function syncFromFirebase()
{
    // Firebase configuration
    $firebaseConfig = [
        'apiKey' => 'AIzaSyDv4biy_nPm2e_iCi4fKKa3tolEvsL68vE',
        'projectId' => 'sense-a3db3'
    ];

    $conn = getDbConnection();
    $syncedCount = 0;
    $errorCount = 0;

    try {
        // Debug: Log the URL being called
        $url = "https://firestore.googleapis.com/v1/projects/{$firebaseConfig['projectId']}/databases/(default)/documents/users?key={$firebaseConfig['apiKey']}";
        error_log("Firebase URL: " . $url);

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
        $curlError = curl_error($ch);
        curl_close($ch);

        // Debug: Log the response
        error_log("Firebase HTTP Code: " . $httpCode);
        error_log("Firebase Response: " . substr($response, 0, 1000)); // First 1000 chars

        if ($curlError) {
            throw new Exception("CURL Error: $curlError");
        }

        if ($httpCode !== 200) {
            throw new Exception("Firebase API Error: HTTP $httpCode - $response");
        }

        $data = json_decode($response, true);

        if (json_last_error() !== JSON_ERROR_NONE) {
            throw new Exception("Invalid JSON response from Firebase");
        }

        // Debug: Check what we received
        error_log("Firebase response decoded: " . print_r($data, true));

        if (isset($data['error'])) {
            throw new Exception("Firebase Error: " . ($data['error']['message'] ?? 'Unknown error'));
        }

        // Check if documents exist
        if (!isset($data['documents'])) {
            error_log("No 'documents' key found in Firebase response");
            throw new Exception("No users collection found in Firebase. Please check your Firestore database.");
        }

        if (empty($data['documents'])) {
            error_log("Documents array is empty");
            throw new Exception("Users collection exists but is empty in Firebase.");
        }

        error_log("Found " . count($data['documents']) . " documents in Firebase");

        foreach ($data['documents'] as $doc) {
            try {
                $uid = basename($doc['name']);
                $fields = $doc['fields'] ?? [];

                error_log("Processing user: " . $uid);
                error_log("User fields: " . print_r($fields, true));

                // Extract user data from Firestore format
                $name = $fields['name']['stringValue'] ?? 'Unknown User';
                $email = $fields['email']['stringValue'] ?? null;
                $phone = $fields['phoneNumber']['stringValue'] ?? null;
                $profileImage = $fields['profileImageUrl']['stringValue'] ?? null;
                $accountStatus = $fields['accountStatus']['stringValue'] ?? 'active';

                // Handle emergency contacts if they exist
                $emergencyContacts = null;
                if (isset($fields['emergencyContacts']['arrayValue']['values'])) {
                    $contacts = [];
                    foreach ($fields['emergencyContacts']['arrayValue']['values'] as $contact) {
                        if (isset($contact['mapValue']['fields'])) {
                            $contactData = [];
                            foreach ($contact['mapValue']['fields'] as $key => $value) {
                                $contactData[$key] = $value['stringValue'] ?? '';
                            }
                            $contacts[] = $contactData;
                        }
                    }
                    $emergencyContacts = json_encode($contacts);
                }

                // Insert/update user in database
                $stmt = $conn->prepare("
                    INSERT INTO users (
                        uid, name, email, phone_number, account_status, is_active, 
                        created_at, updated_at, profile_image_url, emergency_contacts, last_sync_at
                    )
                    VALUES (?, ?, ?, ?, ?, 1, NOW(), NOW(), ?, ?, NOW())
                    ON DUPLICATE KEY UPDATE
                        name = VALUES(name),
                        email = VALUES(email),
                        phone_number = VALUES(phone_number),
                        account_status = VALUES(account_status),
                        updated_at = VALUES(updated_at),
                        profile_image_url = VALUES(profile_image_url),
                        emergency_contacts = VALUES(emergency_contacts),
                        last_sync_at = VALUES(last_sync_at)
                ");

                $stmt->execute([
                    $uid,
                    $name,
                    $email,
                    $phone,
                    $accountStatus,
                    $profileImage,
                    $emergencyContacts
                ]);

                $syncedCount++;
                error_log("Successfully synced user: " . $uid);

            } catch (Exception $e) {
                $errorCount++;
                error_log("Error syncing user $uid: " . $e->getMessage());
            }
        }

        // Log the sync operation
        try {
            $logStmt = $conn->prepare("
                INSERT INTO sync_logs (sync_type, total_records, synced_records, error_records, sync_timestamp)
                VALUES ('firebase_web_sync', ?, ?, ?, NOW())
            ");
            $logStmt->execute([count($data['documents'] ?? []), $syncedCount, $errorCount]);
        } catch (Exception $e) {
            error_log("Sync log error: " . $e->getMessage());
        }

        return [
            'synced' => $syncedCount,
            'errors' => $errorCount,
            'total' => count($data['documents'] ?? [])
        ];

    } catch (Exception $e) {
        error_log("Firebase sync error: " . $e->getMessage());
        throw $e;
    }
}

// Get filter parameters
$search = $_GET['search'] ?? '';
$statusFilter = $_GET['status'] ?? '';
$sortBy = $_GET['sort'] ?? 'created_at';
$sortOrder = $_GET['order'] ?? 'DESC';

// Build query with filters
$whereConditions = [];
$params = [];

if (!empty($search)) {
    $whereConditions[] = "(name LIKE ? OR email LIKE ? OR phone_number LIKE ?)";
    $params[] = "%$search%";
    $params[] = "%$search%";
    $params[] = "%$search%";
}

if ($statusFilter !== '') {
    $whereConditions[] = "is_active = ?";
    $params[] = $statusFilter;
}

$whereClause = !empty($whereConditions) ? "WHERE " . implode(" AND ", $whereConditions) : "";
$orderClause = "ORDER BY $sortBy $sortOrder";

// Get all users with filters
try {
    $conn = getDbConnection();

    // Get total count
    $countQuery = "SELECT COUNT(*) as total FROM users $whereClause";
    $countStmt = $conn->prepare($countQuery);
    $countStmt->execute($params);
    $totalResult = $countStmt->fetch();
    $totalUsers = $totalResult ? $totalResult['total'] : 0;

    // Get users
    $query = "SELECT *, 
                CASE WHEN last_login_at IS NOT NULL THEN last_login_at ELSE created_at END as last_activity
              FROM users $whereClause $orderClause";
    $stmt = $conn->prepare($query);
    $stmt->execute($params);
    $users = $stmt->fetchAll();

    // Get sync stats with null checks
    $syncStatsQuery = "SELECT 
        COUNT(*) as total_syncs,
        MAX(created_at) as last_sync,
        SUM(synced_records) as total_synced
        FROM sync_logs WHERE sync_type = 'user_export'";
    $syncStatsResult = $conn->query($syncStatsQuery)->fetch();
    $syncStats = $syncStatsResult ?: ['total_syncs' => 0, 'last_sync' => null, 'total_synced' => 0];

    // Get Firebase sync stats with null checks
    $firebaseSyncQuery = "SELECT 
        COUNT(*) as firebase_syncs,
        MAX(sync_timestamp) as last_firebase_sync,
        SUM(synced_records) as firebase_synced
        FROM sync_logs WHERE sync_type = 'firebase_web_sync'";
    $firebaseSyncResult = $conn->query($firebaseSyncQuery)->fetch();
    $firebaseSyncStats = $firebaseSyncResult ?: ['firebase_syncs' => 0, 'last_firebase_sync' => null, 'firebase_synced' => 0];

} catch (PDOException $e) {
    error_log("User management error: " . $e->getMessage());
    $error = "Unable to load user data";
    $users = [];
    $totalUsers = 0;
    $syncStats = ['total_syncs' => 0, 'last_sync' => null, 'total_synced' => 0];
    $firebaseSyncStats = ['firebase_syncs' => 0, 'last_firebase_sync' => null, 'firebase_synced' => 0];
}
?>
<!DOCTYPE html>
<html lang="en">

<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>User Management | SecureSense Admin</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <link rel="stylesheet" href="admin-styles.css">
    <script src="https://kit.fontawesome.com/a076d05399.js" crossorigin="anonymous"></script>
</head>

<body>
    <header class="dashboard-header">
        <h1><i class="fas fa-users"></i> User Management</h1>
        <div class="header-actions">
            <!-- Add Firebase Sync Button -->
            <form method="POST" style="display: inline;">
                <button type="submit" name="sync_firebase" class="action-btn firebase-btn"
                    title="Sync users from Firebase">
                    <i class="fab fa-google"></i> Sync Firebase
                </button>
            </form>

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
        <?php if (!empty($message)): ?>
            <div class="success-message">
                <i class="fas fa-check-circle"></i> <?= $message ?>
            </div>
        <?php endif; ?>

        <?php if (!empty($error)): ?>
            <div class="error-message">
                <i class="fas fa-exclamation-circle"></i> <?= $error ?>
            </div>
        <?php endif; ?>

        <!-- Statistics Cards -->
        <section class="stats-grid">
            <div class="stat-card">
                <div class="stat-icon">
                    <i class="fas fa-users"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $totalUsers ?></h3>
                    <p>Total Users</p>
                </div>
            </div>

            <div class="stat-card">
                <div class="stat-icon active">
                    <i class="fas fa-user-check"></i>
                </div>
                <div class="stat-content">
                    <?php
                    $activeUsers = array_filter($users, function ($user) {
                        return $user['is_active']; });
                    ?>
                    <h3><?= count($activeUsers) ?></h3>
                    <p>Active Users</p>
                </div>
            </div>

            <div class="stat-card">
                <div class="stat-icon sync">
                    <i class="fas fa-sync-alt"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $firebaseSyncStats['last_firebase_sync'] ? date('M j', strtotime($firebaseSyncStats['last_firebase_sync'])) : 'Never' ?></h3>
                    <p>Last Sync</p>
                    <small><?= $firebaseSyncStats['firebase_synced'] ?? 0 ?> users synced</small>
                </div>
            </div>

            <!-- Firebase Sync Stats Card -->
            <div class="stat-card">
                <div class="stat-icon firebase">
                    <i class="fab fa-google"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $firebaseSyncStats['firebase_synced'] ?? 0 ?></h3>
                    <p>Firebase Synced</p>
                    <small><?= $firebaseSyncStats['last_firebase_sync'] ? date('M j, Y H:i', strtotime($firebaseSyncStats['last_firebase_sync'])) : 'Never synced' ?></small>
                </div>
            </div>
        </section>

        <!-- Filters and Search -->
        <section class="filters-section">
            <form method="GET" class="filters-form">
                <div class="search-group">
                    <i class="fas fa-search"></i>
                    <input type="text" name="search" placeholder="Search users..."
                        value="<?= htmlspecialchars($search) ?>">
                </div>

                <select name="status">
                    <option value="">All Status</option>
                    <option value="1" <?= $statusFilter === '1' ? 'selected' : '' ?>>Active</option>
                    <option value="0" <?= $statusFilter === '0' ? 'selected' : '' ?>>Inactive</option>
                </select>

                <select name="sort">
                    <option value="created_at" <?= $sortBy === 'created_at' ? 'selected' : '' ?>>Created Date</option>
                    <option value="name" <?= $sortBy === 'name' ? 'selected' : '' ?>>Name</option>
                    <option value="email" <?= $sortBy === 'email' ? 'selected' : '' ?>>Email</option>
                    <option value="last_login_at" <?= $sortBy === 'last_login_at' ? 'selected' : '' ?>>Last Login</option>
                </select>

                <select name="order">
                    <option value="DESC" <?= $sortOrder === 'DESC' ? 'selected' : '' ?>>Descending</option>
                    <option value="ASC" <?= $sortOrder === 'ASC' ? 'selected' : '' ?>>Ascending</option>
                </select>

                <button type="submit" class="action-btn">
                    <i class="fas fa-filter"></i> Filter
                </button>

                <a href="user-management.php" class="secondary-btn">
                    <i class="fas fa-times"></i> Clear
                </a>
            </form>
        </section>

        <!-- User List -->
        <section class="user-list">
            <div class="table-wrapper">
                <table>
                    <thead>
                        <tr>
                            <th>ID</th>
                            <th>UID</th>
                            <th>Name</th>
                            <th>Email</th>
                            <th>Phone</th>
                            <th>Status</th>
                            <th>Created</th>
                            <th>Last Activity</th>
                            <th>Actions</th>
                        </tr>
                    </thead>
                    <tbody>
                        <?php if (empty($users)): ?>
                            <tr>
                                <td colspan="9" class="no-data">
                                    <i class="fas fa-users"></i>
                                    <p>No users found</p>
                                    <small>Try adjusting your filters or sync users from Firebase</small>
                                </td>
                            </tr>
                        <?php else: ?>
                            <?php foreach ($users as $user): ?>
                                <tr class="<?= !$user['is_active'] ? 'inactive-row' : '' ?>">
                                    <td><?= htmlspecialchars($user['id']) ?></td>
                                    <td>
                                        <code><?= htmlspecialchars(substr($user['uid'], 0, 8)) ?>...</code>
                                    </td>
                                    <td>
                                        <div class="user-info">
                                            <?php if ($user['profile_image_url']): ?>
                                                <img src="<?= htmlspecialchars($user['profile_image_url']) ?>" alt="Profile"
                                                    class="user-avatar">
                                            <?php else: ?>
                                                <div class="user-avatar-placeholder">
                                                    <?= strtoupper(substr($user['name'], 0, 1)) ?>
                                                </div>
                                            <?php endif; ?>
                                            <span><?= htmlspecialchars($user['name']) ?></span>
                                        </div>
                                    </td>
                                    <td><?= htmlspecialchars($user['email'] ?? 'N/A') ?></td>
                                    <td><?= htmlspecialchars($user['phone_number'] ?? 'N/A') ?></td>
                                    <td>
                                        <span class="status-badge <?= $user['is_active'] ? 'active' : 'inactive' ?>">
                                            <i class="fas fa-circle"></i>
                                            <?= $user['is_active'] ? 'Active' : 'Inactive' ?>
                                        </span>
                                    </td>
                                    <td><?= $user['created_at'] ? date('M j, Y', strtotime($user['created_at'])) : 'N/A' ?></td>
                                    <td>
                                        <?php if ($user['last_login_at']): ?>
                                            <?= date('M j, Y H:i', strtotime($user['last_login_at'])) ?>
                                        <?php else: ?>
                                            <span class="text-muted">Never</span>
                                        <?php endif; ?>
                                    </td>
                                    <td>
                                        <div class="action-buttons">
                                            <!-- Toggle Status -->
                                            <form method="POST" style="display: inline;">
                                                <input type="hidden" name="user_id" value="<?= $user['id'] ?>">
                                                <input type="hidden" name="new_status"
                                                    value="<?= $user['is_active'] ? 0 : 1 ?>">
                                                <button type="submit" name="toggle_status"
                                                    class="btn-small <?= $user['is_active'] ? 'btn-warning' : 'btn-success' ?>"
                                                    title="<?= $user['is_active'] ? 'Deactivate' : 'Activate' ?>">
                                                    <i class="fas fa-<?= $user['is_active'] ? 'pause' : 'play' ?>"></i>
                                                </button>
                                            </form>

                                            <!-- View Details -->
                                            <button type="button" class="btn-small btn-info"
                                                onclick="viewUserDetails('<?= htmlspecialchars(json_encode($user)) ?>')"
                                                title="View Details">
                                                <i class="fas fa-eye"></i>
                                            </button>

                                            <!-- Delete -->
                                            <form method="POST" style="display: inline;"
                                                onsubmit="return confirm('Are you sure you want to delete this user?')">
                                                <input type="hidden" name="user_id" value="<?= $user['id'] ?>">
                                                <button type="submit" name="delete_user" class="btn-small btn-danger"
                                                    title="Delete">
                                                    <i class="fas fa-trash"></i>
                                                </button>
                                            </form>
                                        </div>
                                    </td>
                                </tr>
                            <?php endforeach; ?>
                        <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </section>
    </main>

    <!-- User Details Modal -->
    <div id="userModal" class="modal">
        <div class="modal-content">
            <span class="close">&times;</span>
            <h2><i class="fas fa-user"></i> User Details</h2>
            <div id="userDetails"></div>
        </div>
    </div>

    <style>
        /* Dark Blue Theme for User Management */
        body {
            background: #0f172a;
            color: #e2e8f0;
        }

        .dashboard-header {
            background: #1e293b;
            border-bottom: 1px solid #334155;
        }

        .dashboard-header h1 {
            color: #ffffff;
        }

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
        .stat-icon.recent { background: #8b5cf6; color: #ffffff; }
        .stat-icon.firebase { background: #ea4335; color: #ffffff; }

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

        .firebase-btn {
            background: #ea4335 !important;
            color: white !important;
        }

        .firebase-btn:hover {
            background: #d32f2f !important;
        }

        .action-btn {
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
            padding: 0.5rem 1rem;
            background: #3b82f6;
            color: white;
            text-decoration: none;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            font-size: 0.9rem;
            transition: background 0.3s;
        }

        .action-btn:hover {
            background: #2563eb;
        }

        .secondary-btn {
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
            padding: 0.5rem 1rem;
            background: #6b7280;
            color: white;
            text-decoration: none;
            border: none;
            border-radius: 6px;
            cursor: pointer;
            font-size: 0.9rem;
            transition: background 0.3s;
        }

        .secondary-btn:hover {
            background: #4b5563;
        }

        .logout-btn {
            background: #ef4444;
            color: white;
            border: none;
            padding: 0.5rem 1rem;
            border-radius: 6px;
            cursor: pointer;
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
            font-size: 0.9rem;
        }

        .logout-btn:hover {
            background: #dc2626;
        }

        .filters-section {
            background: #1e293b;
            border: 1px solid #334155;
            padding: 1.5rem;
            border-radius: 12px;
            margin-bottom: 2rem;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
        }

        .filters-form {
            display: flex;
            gap: 1rem;
            align-items: center;
            flex-wrap: wrap;
        }

        .search-group {
            position: relative;
            flex: 1;
            min-width: 200px;
        }

        .search-group i {
            position: absolute;
            left: 12px;
            top: 50%;
            transform: translateY(-50%);
            color: #94a3b8;
        }

        .search-group input {
            width: 100%;
            padding: 0.5rem 0.5rem 0.5rem 2.5rem;
            border: 2px solid #475569;
            border-radius: 6px;
            font-size: 0.9rem;
            background: #334155;
            color: #ffffff;
        }

        .search-group input::placeholder {
            color: #94a3b8;
        }

        .search-group input:focus {
            outline: none;
            border-color: #3b82f6;
        }

        select {
            padding: 0.5rem;
            border: 2px solid #475569;
            border-radius: 6px;
            font-size: 0.9rem;
            background: #334155;
            color: #ffffff;
        }

        select:focus {
            outline: none;
            border-color: #3b82f6;
        }

        select option {
            background: #334155;
            color: #ffffff;
        }

        .user-list {
            background: #1e293b;
            border: 1px solid #334155;
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
        }

        .table-wrapper {
            overflow-x: auto;
        }

        table {
            width: 100%;
            border-collapse: collapse;
        }

        th, td {
            padding: 1rem;
            text-align: left;
            border-bottom: 1px solid #334155;
        }

        th {
            background: #0f172a;
            font-weight: 600;
            color: #ffffff;
        }

        td {
            color: #cbd5e1;
        }

        tbody tr:hover {
            background: #2d3748;
        }

        .user-info {
            display: flex;
            align-items: center;
            gap: 0.75rem;
        }

        .user-avatar {
            width: 40px;
            height: 40px;
            border-radius: 50%;
            object-fit: cover;
        }

        .user-avatar-placeholder {
            width: 40px;
            height: 40px;
            border-radius: 50%;
            background: #3b82f6;
            color: white;
            display: flex;
            align-items: center;
            justify-content: center;
            font-weight: bold;
        }

        .status-badge {
            display: inline-flex;
            align-items: center;
            gap: 0.25rem;
            padding: 0.25rem 0.75rem;
            border-radius: 20px;
            font-size: 0.8rem;
            font-weight: 600;
        }

        .status-badge.active {
            background: #064e3b;
            color: #10b981;
            border: 1px solid #10b981;
        }

        .status-badge.inactive {
            background: #7f1d1d;
            color: #ef4444;
            border: 1px solid #ef4444;
        }

        .action-buttons {
            display: flex;
            gap: 0.5rem;
        }

        .btn-small {
            padding: 0.375rem;
            border: none;
            border-radius: 4px;
            cursor: pointer;
            font-size: 0.8rem;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            width: 32px;
            height: 32px;
        }

        .btn-success { background: #10b981; color: white; }
        .btn-warning { background: #f59e0b; color: white; }
        .btn-info { background: #3b82f6; color: white; }
        .btn-danger { background: #ef4444; color: white; }

        .btn-small:hover { opacity: 0.8; }

        .no-data {
            text-align: center;
            padding: 3rem;
            color: #94a3b8;
            background: #1e293b;
        }

        .no-data i {
            font-size: 3rem;
            color: #475569;
            margin-bottom: 1rem;
        }

        .inactive-row {
            opacity: 0.6;
        }

        .text-muted {
            color: #94a3b8;
        }

        code {
            background: #334155;
            color: #e2e8f0;
            padding: 0.25rem 0.5rem;
            border-radius: 4px;
            font-family: 'Courier New', monospace;
            font-size: 0.8rem;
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
            margin: 5% auto;
            padding: 2rem;
            border-radius: 12px;
            width: 90%;
            max-width: 600px;
            position: relative;
            color: #ffffff;
        }

        .modal-content h2 {
            color: #ffffff;
            margin-top: 0;
        }

        .close {
            position: absolute;
            right: 1rem;
            top: 1rem;
            color: #94a3b8;
            font-size: 1.5rem;
            font-weight: bold;
            cursor: pointer;
        }

        .close:hover {
            color: #ffffff;
        }

        .user-detail-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 1rem;
            margin-top: 1rem;
        }

        .detail-item {
            padding: 0.75rem;
            background: #334155;
            border: 1px solid #475569;
            border-radius: 6px;
            color: #e2e8f0;
        }

        .detail-item strong {
            color: #ffffff;
        }

        .detail-item.full-width {
            grid-column: 1 / -1;
        }

        .detail-item pre {
            background: #0f172a;
            color: #e2e8f0;
            padding: 0.5rem;
            border-radius: 4px;
            margin-top: 0.5rem;
            overflow-x: auto;
            font-size: 0.8rem;
        }

        /* Success/Error Messages */
        .success-message {
            background: #064e3b;
            border: 1px solid #10b981;
            color: #ffffff;
            padding: 1rem;
            border-radius: 8px;
            margin-bottom: 1rem;
            display: flex;
            align-items: center;
            gap: 0.5rem;
        }

        .error-message {
            background: #7f1d1d;
            border: 1px solid #ef4444;
            color: #ffffff;
            padding: 1rem;
            border-radius: 8px;
            margin-bottom: 1rem;
            display: flex;
            align-items: center;
            gap: 0.5rem;
        }

        @media (max-width: 768px) {
            .filters-form {
                flex-direction: column;
                align-items: stretch;
            }
            
            .search-group {
                min-width: auto;
            }
            
            .header-actions {
                flex-direction: column;
                gap: 0.5rem;
                align-items: stretch;
            }
            
            .stats-grid {
                grid-template-columns: 1fr;
            }
            
            .table-wrapper {
                font-size: 0.8rem;
            }
            
            th, td {
                padding: 0.5rem;
            }
        }
    </style>

    <script>
        // Modal functionality
        const modal = document.getElementById('userModal');
        const span = document.getElementsByClassName('close')[0];

        function viewUserDetails(userDataJson) {
            const user = JSON.parse(userDataJson);
            const detailsHtml = `
                <div class="user-detail-grid">
                    <div class="detail-item">
                        <strong>UID:</strong> ${user.uid}
                    </div>
                    <div class="detail-item">
                        <strong>Name:</strong> ${user.name}
                    </div>
                    <div class="detail-item">
                        <strong>Email:</strong> ${user.email || 'N/A'}
                    </div>
                    <div class="detail-item">
                        <strong>Phone:</strong> ${user.phone_number || 'N/A'}
                    </div>
                    <div class="detail-item">
                        <strong>Status:</strong> ${user.is_active ? 'Active' : 'Inactive'}
                    </div>
                    <div class="detail-item">
                        <strong>Account Status:</strong> ${user.account_status || 'N/A'}
                    </div>
                    <div class="detail-item">
                        <strong>Created:</strong> ${user.created_at ? new Date(user.created_at).toLocaleString() : 'N/A'}
                    </div>
                    <div class="detail-item">
                        <strong>Last Login:</strong> ${user.last_login_at ? new Date(user.last_login_at).toLocaleString() : 'Never'}
                    </div>
                    <div class="detail-item">
                        <strong>Last Sync:</strong> ${user.last_sync_at ? new Date(user.last_sync_at).toLocaleString() : 'Never'}
                    </div>
                    ${user.emergency_contacts ? `
                    <div class="detail-item full-width">
                        <strong>Emergency Contacts:</strong>
                        <pre>${JSON.stringify(JSON.parse(user.emergency_contacts), null, 2)}</pre>
                    </div>
                    ` : ''}
                </div>
            `;

            document.getElementById('userDetails').innerHTML = detailsHtml;
            modal.style.display = 'block';
        }

        span.onclick = function () {
            modal.style.display = 'none';
        }

        window.onclick = function (event) {
            if (event.target === modal) {
                modal.style.display = 'none';
            }
        }
    </script>

    <?php include 'footer.php'; ?>
</body>

</html>