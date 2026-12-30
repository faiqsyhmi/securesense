<?php
require_once __DIR__ . '/auth.php';

if (isset($_SESSION['admin_logged_in'])) {
    header('Location: dashboard.php');
    exit;
}

const MAX_LOGIN_ATTEMPTS = 5; // per IP address in 15 minutes
// Shipped as the default admin password by earlier versions, so it is public.
const LEAKED_DEFAULT_PASSWORD = 'SecureSense@123';

$error = isset($_GET['timeout']) ? 'Your session timed out. Please log in again.' : '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    requireCsrf();
    $username = is_string($_POST['username'] ?? null) ? trim($_POST['username']) : '';
    $password = is_string($_POST['password'] ?? null) ? $_POST['password'] : '';
    $ip = $_SERVER['REMOTE_ADDR'];

    try {
        $conn = getDbConnection();
        $stmt = $conn->prepare('SELECT COUNT(*) FROM login_attempts
            WHERE ip_address = ? AND attempted_at > NOW() - INTERVAL 15 MINUTE');
        $stmt->execute([$ip]);

        if ($stmt->fetchColumn() >= MAX_LOGIN_ATTEMPTS) {
            http_response_code(429);
            $error = 'Too many failed attempts. Try again in 15 minutes.';
        } else {
            $stmt = $conn->prepare('SELECT id, password_hash FROM admins WHERE username = ?');
            $stmt->execute([$username]);
            $admin = $stmt->fetch();

            if (!$admin || !password_verify($password, $admin['password_hash'])) {
                $conn->prepare('INSERT INTO login_attempts (ip_address) VALUES (?)')->execute([$ip]);
                $error = 'Invalid credentials';
            } elseif ($password === LEAKED_DEFAULT_PASSWORD) {
                $error = 'The default password is public and no longer accepted. '
                    . 'Run "php database/setup.php" on the server to set a new one.';
            } else {
                $conn->prepare('DELETE FROM login_attempts WHERE ip_address = ?')->execute([$ip]);
                session_regenerate_id(true);
                $_SESSION = [
                    'admin_logged_in' => true,
                    'admin_id'        => $admin['id'],
                    'ip_address'      => $ip,
                    'user_agent'      => $_SERVER['HTTP_USER_AGENT'] ?? '',
                    'last_activity'   => time(),
                ];
                header('Location: dashboard.php');
                exit;
            }
        }
    } catch (PDOException $e) {
        error_log('Login error: ' . $e->getMessage());
        $error = 'Database unavailable. If this is a new install, run "php database/setup.php" on the server.';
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
    </style>
</head>
<body>
    <div class="login-container">
        <img src="../assets/logo.png" alt="SecureSense Logo" class="logo">
        <h1>Admin Login</h1>
        <?php if (!empty($error)): ?>
            <div class="error"><?= htmlspecialchars($error) ?></div>
        <?php endif; ?>
        <form method="POST" action=""><?= csrfField() ?>
            <input type="text" name="username" placeholder="Username" required />
            <input type="password" name="password" placeholder="Password" required />
            <input type="submit" value="Login" />
        </form>
    </div>
</body>
</html>