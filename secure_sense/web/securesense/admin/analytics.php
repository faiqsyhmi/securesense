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

try {
    $conn = getDbConnection();
    
    // User Analytics
    $totalUsers = $conn->query("SELECT COUNT(*) FROM users")->fetchColumn() ?: 0;
    $activeUsers = $conn->query("SELECT COUNT(*) FROM users WHERE is_active = 1")->fetchColumn() ?: 0;
    $inactiveUsers = $totalUsers - $activeUsers;
    
    // User registration trends (last 12 months)
    $userTrends = $conn->query("
        SELECT 
            DATE_FORMAT(created_at, '%Y-%m') as month,
            COUNT(*) as count
        FROM users 
        WHERE created_at >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
        GROUP BY DATE_FORMAT(created_at, '%Y-%m')
        ORDER BY month
    ")->fetchAll(PDO::FETCH_ASSOC) ?: [];
    
    // Crime Data Analytics
    $totalCrimeRecords = $conn->query("SELECT COUNT(*) FROM crime_data")->fetchColumn() ?: 0;
    $totalCrimeCount = $conn->query("SELECT SUM(count) FROM crime_data")->fetchColumn() ?: 0;
    
    // Top 10 states by crime count
    $topStates = $conn->query("
        SELECT state, SUM(count) as total_crimes
        FROM crime_data 
        GROUP BY state 
        ORDER BY total_crimes DESC 
        LIMIT 10
    ")->fetchAll(PDO::FETCH_ASSOC) ?: [];
    
    // Crime types distribution
    $crimeTypes = $conn->query("
        SELECT type, SUM(count) as total_count
        FROM crime_data 
        GROUP BY type 
        ORDER BY total_count DESC 
        LIMIT 15
    ")->fetchAll(PDO::FETCH_ASSOC) ?: [];
    
    // Monthly crime trends (last 12 months)
    $crimeTrends = $conn->query("
        SELECT 
            DATE_FORMAT(date, '%Y-%m') as month,
            SUM(count) as total_crimes
        FROM crime_data 
        WHERE date >= DATE_SUB(NOW(), INTERVAL 12 MONTH)
        GROUP BY DATE_FORMAT(date, '%Y-%m')
        ORDER BY month
    ")->fetchAll(PDO::FETCH_ASSOC) ?: [];
    
    // Top districts by crime
    $topDistricts = $conn->query("
        SELECT district, state, SUM(count) as total_crimes
        FROM crime_data 
        GROUP BY district, state 
        ORDER BY total_crimes DESC 
        LIMIT 10
    ")->fetchAll(PDO::FETCH_ASSOC) ?: [];
    
    // Recent activity summary
    $recentUsers = $conn->query("
        SELECT COUNT(*) as count
        FROM users 
        WHERE created_at >= DATE_SUB(NOW(), INTERVAL 30 DAY)
    ")->fetchColumn() ?: 0;
    
    $recentCrimeData = $conn->query("
        SELECT COUNT(*) as count
        FROM crime_data 
        WHERE date >= DATE_SUB(NOW(), INTERVAL 30 DAY)
    ")->fetchColumn() ?: 0;

} catch(PDOException $e) {
    error_log("Analytics error: ".$e->getMessage());
    $error = "Unable to load analytics data";
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
    <title>SecureSense Analytics Dashboard</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <link rel="stylesheet" href="admin-styles.css">
    <script src="https://kit.fontawesome.com/a076d05399.js" crossorigin="anonymous"></script>
    <script src="https://cdn.jsdelivr.net/npm/chart.js"></script>
</head>
<body>
    <header class="dashboard-header">
        <h1><i class="fas fa-chart-pie"></i> Analytics Dashboard</h1>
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
        <?php if (isset($error)): ?>
            <div class="error-message">
                <i class="fas fa-exclamation-circle"></i> <?= $error ?>
            </div>
        <?php endif; ?>

        <!-- Summary Statistics -->
        <section class="stats-grid">
            <div class="stat-card">
                <div class="stat-icon">
                    <i class="fas fa-users"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $totalUsers ?></h3>
                    <p>Total Users</p>
                    <small><?= $activeUsers ?> active, <?= $inactiveUsers ?> inactive</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon active">
                    <i class="fas fa-chart-bar"></i>
                </div>
                <div class="stat-content">
                    <h3><?= number_format($totalCrimeCount) ?></h3>
                    <p>Total Crime Cases</p>
                    <small><?= $totalCrimeRecords ?> records</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon sync">
                    <i class="fas fa-calendar"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $recentUsers ?></h3>
                    <p>New Users (30d)</p>
                    <small>Recent registrations</small>
                </div>
            </div>
            
            <div class="stat-card">
                <div class="stat-icon database">
                    <i class="fas fa-plus-circle"></i>
                </div>
                <div class="stat-content">
                    <h3><?= $recentCrimeData ?></h3>
                    <p>New Crime Data (30d)</p>
                    <small>Recent additions</small>
                </div>
            </div>
        </section>

        <!-- Charts Section -->
        <section class="charts-grid">
            <!-- User Activity Chart -->
            <div class="chart-container">
                <div class="chart-header">
                    <h2><i class="fas fa-user-plus"></i> User Registration Trends</h2>
                </div>
                <div class="chart-wrapper">
                    <canvas id="userTrendsChart"></canvas>
                </div>
            </div>

            <!-- User Status Distribution -->
            <div class="chart-container">
                <div class="chart-header">
                    <h2><i class="fas fa-user-check"></i> User Status Distribution</h2>
                </div>
                <div class="chart-wrapper">
                    <canvas id="userStatusChart"></canvas>
                </div>
            </div>

            <!-- Crime Trends Chart -->
            <div class="chart-container full-width">
                <div class="chart-header">
                    <h2><i class="fas fa-chart-line"></i> Crime Data Trends (Last 12 Months)</h2>
                </div>
                <div class="chart-wrapper">
                    <canvas id="crimeTrendsChart"></canvas>
                </div>
            </div>

            <!-- Top States Chart -->
            <div class="chart-container">
                <div class="chart-header">
                    <h2><i class="fas fa-map-marker-alt"></i> Top 10 States by Crime</h2>
                </div>
                <div class="chart-wrapper">
                    <canvas id="topStatesChart"></canvas>
                </div>
            </div>

            <!-- Crime Types Chart -->
            <div class="chart-container">
                <div class="chart-header">
                    <h2><i class="fas fa-exclamation-triangle"></i> Crime Types Distribution</h2>
                </div>
                <div class="chart-wrapper">
                    <canvas id="crimeTypesChart"></canvas>
                </div>
            </div>
        </section>

        <!-- Data Tables Section -->
        <section class="data-tables">
            <div class="table-container">
                <div class="table-header">
                    <h2><i class="fas fa-trophy"></i> Top 10 Districts by Crime</h2>
                </div>
                <div class="table-wrapper">
                    <?php if (!empty($topDistricts)): ?>
                        <table>
                            <thead>
                                <tr>
                                    <th>Rank</th>
                                    <th>District</th>
                                    <th>State</th>
                                    <th>Total Cases</th>
                                </tr>
                            </thead>
                            <tbody>
                                <?php foreach ($topDistricts as $index => $district): ?>
                                    <tr>
                                        <td><span class="rank-badge"><?= $index + 1 ?></span></td>
                                        <td><?= htmlspecialchars($district['district']) ?></td>
                                        <td><?= htmlspecialchars($district['state']) ?></td>
                                        <td><span class="count-badge"><?= number_format($district['total_crimes']) ?></span></td>
                                    </tr>
                                <?php endforeach; ?>
                            </tbody>
                        </table>
                    <?php else: ?>
                        <div class="no-data">
                            <i class="fas fa-chart-bar"></i>
                            <p>No crime data available</p>
                        </div>
                    <?php endif; ?>
                </div>
            </div>

            <div class="table-container">
                <div class="table-header">
                    <h2><i class="fas fa-list"></i> Crime Types Summary</h2>
                </div>
                <div class="table-wrapper">
                    <?php if (!empty($crimeTypes)): ?>
                        <table>
                            <thead>
                                <tr>
                                    <th>Crime Type</th>
                                    <th>Total Cases</th>
                                    <th>Percentage</th>
                                </tr>
                            </thead>
                            <tbody>
                                <?php foreach (array_slice($crimeTypes, 0, 10) as $crime): ?>
                                    <?php $percentage = ($crime['total_count'] / $totalCrimeCount) * 100; ?>
                                    <tr>
                                        <td><?= htmlspecialchars($crime['type']) ?></td>
                                        <td><span class="count-badge"><?= number_format($crime['total_count']) ?></span></td>
                                        <td>
                                            <div class="progress-bar">
                                                <div class="progress-fill" style="width: <?= min($percentage, 100) ?>%"></div>
                                                <span class="progress-text"><?= number_format($percentage, 1) ?>%</span>
                                            </div>
                                        </td>
                                    </tr>
                                <?php endforeach; ?>
                            </tbody>
                        </table>
                    <?php else: ?>
                        <div class="no-data">
                            <i class="fas fa-chart-bar"></i>
                            <p>No crime type data available</p>
                        </div>
                    <?php endif; ?>
                </div>
            </div>
        </section>
    </main>

    <style>
        /* Analytics-specific styles extending the dark theme */
        .charts-grid {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 2rem;
            margin-bottom: 2rem;
        }

        .chart-container {
            background: #1e293b;
            border: 1px solid #334155;
            border-radius: 12px;
            overflow: hidden;
            box-shadow: 0 2px 10px rgba(0,0,0,0.3);
        }

        .chart-container.full-width {
            grid-column: 1 / -1;
        }

        .chart-header {
            padding: 1.5rem;
            background: #0f172a;
            border-bottom: 1px solid #334155;
        }

        .chart-header h2 {
            margin: 0;
            color: #ffffff;
            font-size: 1.1rem;
        }

        .chart-wrapper {
            padding: 2rem;
            height: 300px;
            position: relative;
        }

        .chart-container.full-width .chart-wrapper {
            height: 400px;
        }

        .rank-badge {
            background: #3b82f6;
            color: #ffffff;
            padding: 0.25rem 0.5rem;
            border-radius: 50%;
            font-size: 0.8rem;
            font-weight: 600;
            min-width: 24px;
            text-align: center;
            display: inline-block;
        }

        .progress-bar {
            position: relative;
            background: #334155;
            border-radius: 8px;
            height: 20px;
            overflow: hidden;
        }

        .progress-fill {
            background: linear-gradient(90deg, #3b82f6, #10b981);
            height: 100%;
            transition: width 0.3s ease;
        }

        .progress-text {
            position: absolute;
            top: 50%;
            left: 50%;
            transform: translate(-50%, -50%);
            color: #ffffff;
            font-size: 0.75rem;
            font-weight: 600;
        }

        /* Extend existing dark theme styles */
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

        .data-tables {
            display: grid;
            grid-template-columns: 1fr 1fr;
            gap: 2rem;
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

        .count-badge {
            background: #3b82f6;
            color: #ffffff;
            padding: 0.25rem 0.5rem;
            border-radius: 12px;
            font-size: 0.8rem;
            font-weight: 600;
        }

        .no-data {
            text-align: center;
            padding: 3rem 1rem;
            color: #94a3b8;
        }

        .no-data i {
            font-size: 2rem;
            color: #475569;
            margin-bottom: 0.5rem;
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
            .charts-grid {
                grid-template-columns: 1fr;
            }
            
            .data-tables {
                grid-template-columns: 1fr;
            }
            
            .header-actions {
                flex-direction: column;
                gap: 0.5rem;
                align-items: stretch;
            }
        }
    </style>

    <script>
        // Chart.js configuration for dark theme
        Chart.defaults.color = '#cbd5e1';
        Chart.defaults.borderColor = '#334155';
        Chart.defaults.backgroundColor = '#1e293b';

        // User Registration Trends Chart
        const userTrendsCtx = document.getElementById('userTrendsChart').getContext('2d');
        new Chart(userTrendsCtx, {
            type: 'line',
            data: {
                labels: <?= json_encode(array_column($userTrends, 'month')) ?>,
                datasets: [{
                    label: 'New Users',
                    data: <?= json_encode(array_column($userTrends, 'count')) ?>,
                    borderColor: '#3b82f6',
                    backgroundColor: 'rgba(59, 130, 246, 0.1)',
                    tension: 0.4,
                    fill: true
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                    legend: {
                        labels: { color: '#cbd5e1' }
                    }
                },
                scales: {
                    y: {
                        beginAtZero: true,
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    },
                    x: {
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    }
                }
            }
        });

        // User Status Distribution Chart
        const userStatusCtx = document.getElementById('userStatusChart').getContext('2d');
        new Chart(userStatusCtx, {
            type: 'doughnut',
            data: {
                labels: ['Active Users', 'Inactive Users'],
                datasets: [{
                    data: [<?= $activeUsers ?>, <?= $inactiveUsers ?>],
                    backgroundColor: ['#10b981', '#ef4444'],
                    borderColor: ['#059669', '#dc2626'],
                    borderWidth: 2
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                    legend: {
                        position: 'bottom',
                        labels: { color: '#cbd5e1', padding: 20 }
                    }
                }
            }
        });

        // Crime Trends Chart
        const crimeTrendsCtx = document.getElementById('crimeTrendsChart').getContext('2d');
        new Chart(crimeTrendsCtx, {
            type: 'bar',
            data: {
                labels: <?= json_encode(array_column($crimeTrends, 'month')) ?>,
                datasets: [{
                    label: 'Crime Cases',
                    data: <?= json_encode(array_column($crimeTrends, 'total_crimes')) ?>,
                    backgroundColor: 'rgba(239, 68, 68, 0.8)',
                    borderColor: '#dc2626',
                    borderWidth: 1
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                    legend: {
                        labels: { color: '#cbd5e1' }
                    }
                },
                scales: {
                    y: {
                        beginAtZero: true,
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    },
                    x: {
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    }
                }
            }
        });

        // Top States Chart
        const topStatesCtx = document.getElementById('topStatesChart').getContext('2d');
        new Chart(topStatesCtx, {
            type: 'horizontalBar',
            data: {
                labels: <?= json_encode(array_column($topStates, 'state')) ?>,
                datasets: [{
                    label: 'Total Crime Cases',
                    data: <?= json_encode(array_column($topStates, 'total_crimes')) ?>,
                    backgroundColor: 'rgba(139, 92, 246, 0.8)',
                    borderColor: '#7c3aed',
                    borderWidth: 1
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                indexAxis: 'y',
                plugins: {
                    legend: {
                        labels: { color: '#cbd5e1' }
                    }
                },
                scales: {
                    y: {
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    },
                    x: {
                        beginAtZero: true,
                        grid: { color: '#334155' },
                        ticks: { color: '#cbd5e1' }
                    }
                }
            }
        });

        // Crime Types Chart
        const crimeTypesCtx = document.getElementById('crimeTypesChart').getContext('2d');
        new Chart(crimeTypesCtx, {
            type: 'pie',
            data: {
                labels: <?= json_encode(array_slice(array_column($crimeTypes, 'type'), 0, 8)) ?>,
                datasets: [{
                    data: <?= json_encode(array_slice(array_column($crimeTypes, 'total_count'), 0, 8)) ?>,
                    backgroundColor: [
                        '#3b82f6', '#10b981', '#f59e0b', '#ef4444',
                        '#8b5cf6', '#06b6d4', '#84cc16', '#f97316'
                    ],
                    borderWidth: 2,
                    borderColor: '#1e293b'
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: {
                    legend: {
                        position: 'bottom',
                        labels: { 
                            color: '#cbd5e1', 
                            padding: 15,
                            font: { size: 11 }
                        }
                    }
                }
            }
        });
    </script>
</body>
</html>