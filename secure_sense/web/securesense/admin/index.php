<?php
require_once '../db.php';
session_start();

// Enhanced error reporting for debugging
error_reporting(E_ALL);
ini_set('display_errors', 1);

// Security headers
header("X-Frame-Options: DENY");
header("X-Content-Type-Options: nosniff");
header("X-XSS-Protection: 1; mode=block");
header("Referrer-Policy: strict-origin-when-cross-origin");

// Redirect if already logged in
if (isset($_SESSION['admin_logged_in'])) {
    header('Location: dashboard.php');
    exit;
}

$error = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $username = trim($_POST['username'] ?? '');
    $password = trim($_POST['password'] ?? '');
    
    if (empty($username) || empty($password)) {
        $error = "Please enter both username and password";
    } else {
        try {
            $conn = getDbConnection();
            
            // Debug connection
            if (!$conn) {
                throw new Exception("Failed to connect to database");
            }
            
            $stmt = $conn->prepare("SELECT id, password_hash FROM admins WHERE username = ?");
            if (!$stmt) {
                throw new Exception("Prepare failed: " . implode(" ", $conn->errorInfo()));
            }
            
            $stmt->execute([$username]);
            $admin = $stmt->fetch();
            
            if ($admin && password_verify($password, $admin['password_hash'])) {
                session_regenerate_id(true);
                $_SESSION['admin_logged_in'] = true;
                $_SESSION['admin_id'] = $admin['id'];
                $_SESSION['ip_address'] = $_SERVER['REMOTE_ADDR'];
                $_SESSION['user_agent'] = $_SERVER['HTTP_USER_AGENT'];
                $_SESSION['last_activity'] = time();
                header('Location: dashboard.php');
                exit;
            } else {
                $error = "Invalid credentials";
                sleep(1); // Basic brute force protection
            }
        } catch(PDOException $e) {
            error_log("Login error: ".$e->getMessage());
            $error = "Database error: " . $e->getMessage(); // Show actual error for debugging
        } catch(Exception $e) {
            error_log("System error: ".$e->getMessage());
            $error = $e->getMessage();
        }
    }
}
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
    <title>SecureSense Admin Login</title>
    <link rel="icon" href="../assets/logo.png" type="image/png">
    <style>
        :root {
            --primary-color: #00c9a7;
            --bg-color: #0e1014;
            --text-color: #ffffff;
            --error-color: #ff5f57;
        }
        * {
            box-sizing: border-box;
        }
        body {
            margin: 0;
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            background: linear-gradient(135deg, #0e1014 0%, #1a1c22 100%);
            color: var(--text-color);
            display: flex;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
            padding: 1rem;
        }
        .login-container {
            background: rgba(255, 255, 255, 0.05);
            border: 1px solid rgba(255, 255, 255, 0.1);
            backdrop-filter: blur(12px);
            padding: 2rem;
            border-radius: 16px;
            width: 100%;
            max-width: 400px;
            box-shadow: 0 8px 24px rgba(0, 0, 0, 0.25);
        }
        .login-container h1 {
            margin-bottom: 1.5rem;
            text-align: center;
            font-size: 1.8rem;
            color: var(--primary-color);
        }
        .login-container input[type="text"],
        .login-container input[type="password"] {
            width: 100%;
            padding: 0.75rem;
            margin-bottom: 1rem;
            border: none;
            border-radius: 8px;
            background-color: rgba(255, 255, 255, 0.1);
            color: var(--text-color);
        }
        .login-container input[type="submit"] {
            width: 100%;
            padding: 0.75rem;
            background-color: var(--primary-color);
            border: none;
            border-radius: 8px;
            color: #000;
            font-weight: bold;
            cursor: pointer;
            transition: background-color 0.3s ease;
        }
        .login-container input[type="submit"]:hover {
            background-color: #00b097;
        }
        .error {
            color: var(--error-color);
            text-align: center;
            margin-bottom: 1rem;
            font-size: 0.95rem;
            padding: 0.5rem;
            background: rgba(255, 95, 87, 0.1);
            border-radius: 4px;
        }
        .logo {
            display: block;
            margin: 0 auto 1.5rem auto;
            height: 60px;
        }
        .debug-info {
            font-size: 0.8rem;
            color: #999;
            margin-top: 1rem;
            padding: 0.5rem;
            background: rgba(0,0,0,0.2);
            border-radius: 4px;
        }
    </style>
</head>
<body>
    <div class="login-container">
        <img src="../assets/logo.png" alt="SecureSense Logo" class="logo">
        <h1>Admin Login</h1>
        <?php if (!empty($error)): ?>
            <div class="error"><?= htmlspecialchars($error) ?></div>
        <?php endif; ?>
        <form method="POST" action="">
            <input type="text" name="username" placeholder="Username" required />
            <input type="password" name="password" placeholder="Password" required />
            <input type="submit" value="Login" />
        </form>
        
        <?php if (isset($_GET['debug'])): ?>
            <div class="debug-info">
                <?php
                try {
                    $testConn = getDbConnection();
                    echo "Database connection successful!<br>";
                    echo "MySQL server version: " . $testConn->getAttribute(PDO::ATTR_SERVER_VERSION);
                } catch(PDOException $e) {
                    echo "Connection failed: " . $e->getMessage();
                }
                ?>
            </div>
        <?php endif; ?>
    </div>
</body>
</html>