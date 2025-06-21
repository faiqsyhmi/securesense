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

$message = '';
$error = '';

// Handle feedback actions
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (isset($_POST['mark_read'])) {
        $feedbackId = $_POST['feedback_id'];
        try {
            $conn = getDbConnection();
            $stmt = $conn->prepare("UPDATE feedback SET is_read = 1, read_at = NOW() WHERE id = ?");
            $stmt->execute([$feedbackId]);
            $message = "Feedback marked as read";
        } catch (PDOException $e) {
            error_log("Mark read error: " . $e->getMessage());
            $error = "Failed to mark feedback as read";
        }
    }
    
    if (isset($_POST['delete_feedback'])) {
        $feedbackId = $_POST['feedback_id'];
        try {
            $conn = getDbConnection();
            $stmt = $conn->prepare("DELETE FROM feedback WHERE id = ?");
            $stmt->execute([$feedbackId]);
            $message = "Feedback deleted successfully";
        } catch (PDOException $e) {
            error_log("Delete feedback error: " . $e->getMessage());
            $error = "Failed to delete feedback";
        }
    }
    
    if (isset($_POST['respond_feedback'])) {
        $feedbackId = $_POST['feedback_id'];
        $response = $_POST['admin_response'];
        try {
            $conn = getDbConnection();
            $stmt = $conn->prepare("UPDATE feedback SET admin_response = ?, responded_at = NOW(), is_read = 1 WHERE id = ?");
            $stmt->execute([$response, $feedbackId]);
            $message = "Response sent successfully";
        } catch (PDOException $e) {
            error_log("Response error: " . $e->getMessage());
            $error = "Failed to send response";
        }
    }
}

// Get filter parameters
$statusFilter = $_GET['status'] ?? '';
$typeFilter = $_GET['type'] ?? '';
$moodFilter = $_GET['mood'] ?? '';
$sortBy = $_GET['sort'] ?? 'timestamp';
$sortOrder = $_GET['order'] ?? 'DESC';

// Build query with filters
$whereConditions = [];
$params = [];

if ($statusFilter !== '') {
    $whereConditions[] = "f.is_read = ?";
    $params[] = $statusFilter;
}

if (!empty($typeFilter)) {
    $whereConditions[] = "f.feedback_type = ?";
    $params[] = $typeFilter;
}

if (!empty($moodFilter)) {
    $whereConditions[] = "f.mood = ?";
    $params[] = $moodFilter;
}

$whereClause = !empty($whereConditions) ? "WHERE " . implode(" AND ", $whereConditions) : "";
$orderClause = "ORDER BY f.$sortBy $sortOrder";

try {
    $conn = getDbConnection();
    
    // Get feedback statistics
    $totalFeedback = $conn->query("SELECT COUNT(*) FROM feedback")->fetchColumn() ?: 0;
    $unreadFeedback = $conn->query("SELECT COUNT(*) FROM feedback WHERE is_read = 0")->fetchColumn() ?: 0;
    $respondedFeedback = $conn->query("SELECT COUNT(*) FROM feedback WHERE admin_response IS NOT NULL")->fetchColumn() ?: 0;
    $recentFeedback = $conn->query("SELECT COUNT(*) FROM feedback WHERE timestamp >= DATE_SUB(NOW(), INTERVAL 7 DAY)")->fetchColumn() ?: 0;
    
    // Get feedback types and moods
    $feedbackTypes = $conn->query("SELECT DISTINCT feedback_type FROM feedback ORDER BY feedback_type")->fetchAll(PDO::FETCH_COLUMN) ?: [];
    $feedbackMoods = $conn->query("SELECT DISTINCT mood FROM feedback ORDER BY mood")->fetchAll(PDO::FETCH_COLUMN) ?: [];
    
    // Get average rating
    $avgRating = $conn->query("SELECT ROUND(AVG(rating), 1) FROM feedback")->fetchColumn() ?: 0;
    
    // Updated query to properly join with users table using user_id
    $query = "SELECT f.*, 
          COALESCE(u.name, f.user_name) as display_name,
          COALESCE(u.email, f.user_email) as display_email,
          COALESCE(u.phone_number, f.user_phone) as display_phone
          FROM feedback f 
          LEFT JOIN users u ON f.user_id = u.uid 
          $whereClause $orderClause";
    $stmt = $conn->prepare($query);
    $stmt->execute($params);
    $feedbackList = $stmt->fetchAll() ?: [];

} catch(PDOException $e) {
    error_log("Feedback error: ".$e->getMessage());
    $error = "Unable to load feedback data: " . $e->getMessage();
    $feedbackList = [];
    $totalFeedback = $unreadFeedback = $respondedFeedback = $recentFeedback = $avgRating = 0;
    $feedbackTypes = $feedbackMoods = [];
}

// Helper function for mood emoji
function getMoodEmoji($mood) {
    switch(strtolower($mood)) {
        case 'happy': return '😊';
        case 'unhappy': return '😞';
        case 'confused': return '😕';
        case 'neutral': return '😐';
        default: return '😐';
    }
}

// Helper function for mood color
function getMoodColor($mood) {
    switch(strtolower($mood)) {
        case 'happy': return '#10b981';
        case 'unhappy': return '#ef4444';
        case 'confused': return '#f59e0b';
        case 'neutral': return '#6b7280';
        default: return '#6b7280';
    }
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
    <title>Feedback Management | SecureSense Admin</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <link rel="stylesheet" href="admin-styles.css">
    <script src="https://kit.fontawesome.com/a076d05399.js" crossorigin="anonymous"></script>
</head>
<body>
    <header class="dashboard-header">
        <h1><i class="fas fa-comments"></i> Feedback Management</h1>
        <div class="header-actions">
            <a href="dashboard.php" class="action-btn">
                <i class="fas fa-tachometer-alt"></i> Dashboard
            </a>
            <a href="user-management.php" class="action-btn">
                <i class="fas fa-users"></i> Users
            </a>
            <form action="logout.php" method="POST" style="display: inline;">
                <button type="submit" class="logout-btn">
                    <i class="fas fa-sign-out-alt"></i> Logout
                </button>
            </form>
        </div>
    </header>

    <main class="dashboard-content">
        <?php if (isset($message) && !empty($message)): ?>
            <div class="success-message">
                <i class="fas fa-check-circle"></i> <?= htmlspecialchars($message) ?>
            </div>
        <?php endif; ?>

        <?php if (isset($error) && !empty($error)): ?>
            <div class="error-message">
                <i class="fas fa-exclamation-circle"></i> <?= htmlspecialchars($error) ?>
            </div>
        <?php endif; ?>

        <!-- Enhanced Statistics Cards -->
        <section class="stats-grid">
            <div class="stat-card">
                <div class="stat-icon">
                    <i class="fas fa-comments"></i>
                </div>
                <div class="stat-content">
                    <h3><?= number_format($totalFeedback) ?></h3>
                    <p>Total Feedback</p>
                    <small>All time submissions</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon active">
                    <i class="fas fa-envelope"></i>
                </div>
                <div class="stat-content">
                    <h3><?= number_format($unreadFeedback) ?></h3>
                    <p>Unread</p>
                    <small><?= $unreadFeedback > 0 ? 'Needs attention' : 'All caught up!' ?></small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon sync">
                    <i class="fas fa-star"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $avgRating ?></h3>
                    <p>Avg Rating</p>
                    <small>User satisfaction</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon database">
                    <i class="fas fa-calendar-week"></i>
                </div>
                <div class="stat-content">
                    <h3><?= number_format($recentFeedback) ?></h3>
                    <p>This Week</p>
                    <small>Recent feedback</small>
                </div>
            </div>
        </section>

        <!-- Enhanced Filters Section -->
        <section class="filters-section">
            <form method="GET" class="filters-form">
                <select name="status">
                    <option value="">All Status</option>
                    <option value="0" <?= $statusFilter === '0' ? 'selected' : '' ?>>Unread</option>
                    <option value="1" <?= $statusFilter === '1' ? 'selected' : '' ?>>Read</option>
                </select>

                <select name="type">
                    <option value="">All Types</option>
                    <?php foreach ($feedbackTypes as $type): ?>
                        <option value="<?= htmlspecialchars($type) ?>" <?= $typeFilter === $type ? 'selected' : '' ?>>
                            <?= htmlspecialchars(ucwords(str_replace('_', ' ', $type))) ?>
                        </option>
                    <?php endforeach; ?>
                </select>

                <select name="mood">
                    <option value="">All Moods</option>
                    <?php foreach ($feedbackMoods as $mood): ?>
                        <option value="<?= htmlspecialchars($mood) ?>" <?= $moodFilter === $mood ? 'selected' : '' ?>>
                            <?= getMoodEmoji($mood) ?> <?= htmlspecialchars(ucfirst($mood)) ?>
                        </option>
                    <?php endforeach; ?>
                </select>

                <select name="sort">
                    <option value="timestamp" <?= $sortBy === 'timestamp' ? 'selected' : '' ?>>Date</option>
                    <option value="rating" <?= $sortBy === 'rating' ? 'selected' : '' ?>>Rating</option>
                    <option value="feedback_type" <?= $sortBy === 'feedback_type' ? 'selected' : '' ?>>Type</option>
                    <option value="mood" <?= $sortBy === 'mood' ? 'selected' : '' ?>>Mood</option>
                </select>

                <select name="order">
                    <option value="DESC" <?= $sortOrder === 'DESC' ? 'selected' : '' ?>>Newest First</option>
                    <option value="ASC" <?= $sortOrder === 'ASC' ? 'selected' : '' ?>>Oldest First</option>
                </select>

                <button type="submit" class="action-btn">
                    <i class="fas fa-filter"></i> Filter
                </button>

                <a href="feedback.php" class="secondary-btn">
                    <i class="fas fa-times"></i> Clear
                </a>
            </form>
        </section>

        <!-- Enhanced Feedback List -->
        <section class="feedback-list">
            <?php if (empty($feedbackList)): ?>
                <div class="no-data">
                    <i class="fas fa-comments"></i>
                    <h3>No feedback found</h3>
                    <p>Users haven't submitted any feedback yet, or try adjusting your filters.</p>
                </div>
            <?php else: ?>
                <div class="feedback-grid">
                    <?php foreach ($feedbackList as $feedback): ?>
                        <div class="feedback-card <?= !$feedback['is_read'] ? 'unread' : '' ?>">
                            <div class="feedback-header">
                                <div class="user-info">
                                    <div class="user-avatar-placeholder">
                                        <?= strtoupper(substr($feedback['display_name'] ?? 'U', 0, 1)) ?>
                                    </div>
                                    <div class="user-details">
                                        <h4><?= htmlspecialchars($feedback['display_name'] ?? 'Anonymous User') ?></h4>
                                        <small><?= htmlspecialchars($feedback['display_email'] ?? 'No email') ?></small>
                                        <?php if (!empty($feedback['display_phone'])): ?>
                                            <small><?= htmlspecialchars($feedback['display_phone']) ?></small>
                                        <?php endif; ?>
                                    </div>
                                </div>
                                <div class="feedback-meta">
                                    <span class="feedback-type"><?= htmlspecialchars(ucwords(str_replace('_', ' ', $feedback['feedback_type'] ?? 'general'))) ?></span>
                                    <?php if (!$feedback['is_read']): ?>
                                        <span class="unread-badge">New</span>
                                    <?php endif; ?>
                                </div>
                            </div>
                            
                            <!-- Enhanced Rating with Mood -->
                            <div class="rating-mood-section">
                                <?php if (isset($feedback['rating']) && $feedback['rating']): ?>
                                    <div class="rating">
                                        <?php for ($i = 1; $i <= 5; $i++): ?>
                                            <i class="fas fa-star <?= $i <= $feedback['rating'] ? 'filled' : '' ?>"></i>
                                        <?php endfor; ?>
                                        <span class="rating-text"><?= $feedback['rating'] ?>/5</span>
                                    </div>
                                <?php endif; ?>
                                
                                <?php if (!empty($feedback['mood'])): ?>
                                    <div class="mood-indicator" style="background-color: <?= getMoodColor($feedback['mood']) ?>20; color: <?= getMoodColor($feedback['mood']) ?>;">
                                        <span class="mood-emoji"><?= getMoodEmoji($feedback['mood']) ?></span>
                                        <span class="mood-text"><?= htmlspecialchars(ucfirst($feedback['mood'])) ?></span>
                                    </div>
                                <?php endif; ?>
                            </div>
                            
                            <div class="feedback-content">
                                <p><?= nl2br(htmlspecialchars($feedback['message'])) ?></p>
                            </div>
                            
                            <?php if ($feedback['admin_response']): ?>
                                <div class="admin-response">
                                    <div class="response-header">
                                        <i class="fas fa-reply"></i>
                                        <span>Admin Response</span>
                                        <small><?= date('M j, Y H:i', strtotime($feedback['responded_at'])) ?></small>
                                    </div>
                                    <p><?= nl2br(htmlspecialchars($feedback['admin_response'])) ?></p>
                                </div>
                            <?php endif; ?>
                            
                            <div class="feedback-footer">
                                <div class="feedback-date">
                                    <i class="fas fa-clock"></i>
                                    <?= date('M j, Y H:i', strtotime($feedback['timestamp'])) ?>
                                </div>
                                
                                <div class="feedback-actions">
                                    <?php if (!$feedback['is_read']): ?>
                                        <form method="POST" style="display: inline;">
                                            <input type="hidden" name="feedback_id" value="<?= $feedback['id'] ?>">
                                            <button type="submit" name="mark_read" class="btn-small btn-info" title="Mark as Read">
                                                <i class="fas fa-check"></i>
                                            </button>
                                        </form>
                                    <?php endif; ?>
                                    
                                    <button type="button" class="btn-small btn-success" 
                                            onclick="openResponseModal(<?= $feedback['id'] ?>, '<?= htmlspecialchars($feedback['admin_response'] ?? '', ENT_QUOTES) ?>')"
                                            title="<?= $feedback['admin_response'] ? 'Edit Response' : 'Respond' ?>">
                                        <i class="fas fa-reply"></i>
                                    </button>
                                    
                                    <form method="POST" style="display: inline;" 
                                          onsubmit="return confirm('Are you sure you want to delete this feedback?')">
                                        <input type="hidden" name="feedback_id" value="<?= $feedback['id'] ?>">
                                        <button type="submit" name="delete_feedback" class="btn-small btn-danger" title="Delete">
                                            <i class="fas fa-trash"></i>
                                        </button>
                                    </form>
                                </div>
                            </div>
                        </div>
                    <?php endforeach; ?>
                </div>
            <?php endif; ?>
        </section>
    </main>

    <!-- Response Modal -->
    <div id="responseModal" class="modal">
        <div class="modal-content">
            <span class="close">&times;</span>
            <h2><i class="fas fa-reply"></i> Respond to Feedback</h2>
            <form method="POST">
                <input type="hidden" name="feedback_id" id="modalFeedbackId">
                <div class="form-group">
                    <label for="admin_response">Your Response:</label>
                    <textarea name="admin_response" id="modalResponse" rows="5" 
                              placeholder="Write your response to the user..." required></textarea>
                </div>
                <div class="modal-actions">
                    <button type="submit" name="respond_feedback" class="submit-btn">
                        <i class="fas fa-paper-plane"></i> Send Response
                    </button>
                    <button type="button" class="cancel-btn" onclick="closeResponseModal()">
                        <i class="fas fa-times"></i> Cancel
                    </button>
                </div>
            </form>
        </div>
    </div>

    <!-- Enhanced CSS (same as before but with responsive improvements) -->
    <style>
        /* All the existing CSS remains the same... */
        /* Adding just the responsive improvements */
        
        body {
            background: #0f172a;
            color: #e2e8f0;
        }

        .dashboard-header {
            background: #1e293b;
            border-bottom: 1px solid #334155;
            padding: 1rem 2rem;
            display: flex;
            justify-content: space-between;
            align-items: center;
        }

        .dashboard-header h1 {
            color: #ffffff;
            margin: 0;
            display: flex;
            align-items: center;
            gap: 0.5rem;
        }

        .dashboard-content {
            padding: 2rem;
            max-width: 1400px;
            margin: 0 auto;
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

        .stat-icon.active { background: #10b981; }
        .stat-icon.sync { background: #f59e0b; }
        .stat-icon.database { background: #8b5cf6; }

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

        select {
            padding: 0.5rem;
            border: 2px solid #475569;
            border-radius: 6px;
            font-size: 0.9rem;
            background: #334155;
            color: #ffffff;
            min-width: 120px;
        }

        select:focus {
            outline: none;
            border-color: #3b82f6;
        }

        .feedback-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(400px, 1fr));
            gap: 1.5rem;
        }

        .feedback-card {
            background: #1e293b;
            border: 1px solid #334155;
            border-radius: 12px;
            padding: 1.5rem;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
            transition: transform 0.3s ease;
        }

        .feedback-card.unread {
            border-left: 4px solid #3b82f6;
            background: #1e2a3d;
        }

        .feedback-card:hover {
            transform: translateY(-2px);
        }

        .feedback-header {
            display: flex;
            justify-content: space-between;
            align-items: flex-start;
            margin-bottom: 1rem;
        }

        .user-info {
            display: flex;
            align-items: center;
            gap: 0.75rem;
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

        .user-details {
            display: flex;
            flex-direction: column;
            gap: 0.125rem;
        }

        .user-details h4 {
            margin: 0;
            color: #ffffff;
            font-size: 0.9rem;
        }

        .user-details small {
            color: #94a3b8;
            font-size: 0.75rem;
        }

        .feedback-meta {
            display: flex;
            flex-direction: column;
            align-items: flex-end;
            gap: 0.5rem;
        }

        .feedback-type {
            background: #334155;
            color: #cbd5e1;
            padding: 0.25rem 0.5rem;
            border-radius: 12px;
            font-size: 0.75rem;
            text-transform: uppercase;
        }

        .unread-badge {
            background: #3b82f6;
            color: white;
            padding: 0.25rem 0.5rem;
            border-radius: 12px;
            font-size: 0.75rem;
            font-weight: 600;
        }

        .rating-mood-section {
            display: flex;
            justify-content: space-between;
            align-items: center;
            margin-bottom: 1rem;
            flex-wrap: wrap;
            gap: 0.5rem;
        }

        .rating {
            display: flex;
            align-items: center;
        }

        .rating .fas.fa-star {
            color: #475569;
            margin-right: 0.25rem;
        }

        .rating .fas.fa-star.filled {
            color: #fbbf24;
        }

        .rating-text {
            margin-left: 0.5rem;
            color: #94a3b8;
            font-size: 0.9rem;
        }

        .mood-indicator {
            display: inline-flex;
            align-items: center;
            gap: 0.5rem;
            padding: 0.25rem 0.75rem;
            border-radius: 20px;
            font-size: 0.8rem;
            font-weight: 600;
        }

        .mood-emoji {
            font-size: 1rem;
        }

        .feedback-content p {
            color: #cbd5e1;
            line-height: 1.6;
            margin: 0;
        }

        .admin-response {
            background: #0f172a;
            border: 1px solid #334155;
            border-radius: 8px;
            padding: 1rem;
            margin-top: 1rem;
        }

        .response-header {
            display: flex;
            align-items: center;
            gap: 0.5rem;
            margin-bottom: 0.5rem;
            color: #10b981;
            font-size: 0.85rem;
            font-weight: 600;
        }

        .response-header small {
            margin-left: auto;
            color: #94a3b8;
        }

        .admin-response p {
            margin: 0;
            color: #cbd5e1;
            font-size: 0.9rem;
        }

        .feedback-footer {
            display: flex;
            justify-content: space-between;
            align-items: center;
            margin-top: 1rem;
            padding-top: 1rem;
            border-top: 1px solid #334155;
        }

        .feedback-date {
            color: #94a3b8;
            font-size: 0.8rem;
            display: flex;
            align-items: center;
            gap: 0.5rem;
        }

        .feedback-actions {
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
        .btn-info { background: #3b82f6; color: white; }
        .btn-danger { background: #ef4444; color: white; }

        .btn-small:hover { opacity: 0.8; }

        .no-data {
            text-align: center;
            padding: 4rem 2rem;
            color: #94a3b8;
            background: #1e293b;
            border: 1px solid #334155;
            border-radius: 12px;
        }

        .no-data i {
            font-size: 3rem;
            color: #475569;
            margin-bottom: 1rem;
        }

        /* Modal styles */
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
            color: #ffffff;
        }

        .close {
            color: #94a3b8;
            float: right;
            font-size: 1.5rem;
            font-weight: bold;
            cursor: pointer;
        }

        .close:hover {
            color: #ffffff;
        }

        .form-group {
            margin-bottom: 1rem;
        }

        .form-group label {
            display: block;
            margin-bottom: 0.5rem;
            color: #ffffff;
            font-weight: 600;
        }

        .form-group textarea {
            width: 100%;
            padding: 0.75rem;
            border: 2px solid #475569;
            border-radius: 6px;
            background: #334155;
            color: #ffffff;
            resize: vertical;
            font-family: inherit;
            box-sizing: border-box;
        }

        .form-group textarea:focus {
            outline: none;
            border-color: #3b82f6;
        }

        .form-group textarea::placeholder {
            color: #94a3b8;
        }

        .modal-actions {
            display: flex;
            gap: 1rem;
            justify-content: flex-end;
            margin-top: 1.5rem;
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
            .dashboard-content {
                padding: 1rem;
            }
            
            .dashboard-header {
                padding: 1rem;
                flex-direction: column;
                gap: 1rem;
                align-items: stretch;
            }
            
            .header-actions {
                justify-content: center;
                flex-wrap: wrap;
            }
            
            .feedback-grid {
                grid-template-columns: 1fr;
            }
            
            .filters-form {
                flex-direction: column;
                align-items: stretch;
            }
            
            .filters-form select, 
            .filters-form button, 
            .filters-form a {
                width: 100%;
            }
            
            .feedback-header {
                flex-direction: column;
                gap: 1rem;
            }
            
            .feedback-meta {
                align-items: flex-start;
                flex-direction: row;
                gap: 0.5rem;
            }

            .rating-mood-section {
                flex-direction: column;
                align-items: flex-start;
            }

            .feedback-footer {
                flex-direction: column;
                gap: 1rem;
                align-items: flex-start;
            }

            .modal-content {
                margin: 10% auto;
                width: 95%;
            }

            .modal-actions {
                flex-direction: column;
            }
        }
    </style>

    <script>
        // Modal functionality
        const modal = document.getElementById('responseModal');
        const span = document.getElementsByClassName('close')[0];

        function openResponseModal(feedbackId, currentResponse = '') {
            document.getElementById('modalFeedbackId').value = feedbackId;
            document.getElementById('modalResponse').value = currentResponse;
            modal.style.display = 'block';
        }

        function closeResponseModal() {
            modal.style.display = 'none';
        }

        span.onclick = closeResponseModal;

        window.onclick = function(event) {
            if (event.target === modal) {
                closeResponseModal();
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