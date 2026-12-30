<?php
/** Session, CSRF and output helpers. Every admin page includes this first. */
require_once __DIR__ . '/../db.php';

ini_set('display_errors', '0');
header('X-Frame-Options: DENY');
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: same-origin');

session_set_cookie_params([
    'httponly' => true,
    'samesite' => 'Strict',
    'secure'   => ($_SERVER['HTTPS'] ?? 'off') !== 'off',
]);
session_start();

const SESSION_TIMEOUT = 1800; // 30 minutes

function e($value): string
{
    return htmlspecialchars((string) $value, ENT_QUOTES, 'UTF-8');
}

/** First character of a name, upper-cased and escaped, for avatar badges. */
function initial(?string $name): string
{
    return e(preg_match('/\S/u', (string) $name, $m) ? strtoupper($m[0]) : 'U');
}

/** JSON that is safe inside a <script> block. */
function jsJson($value): string
{
    return json_encode($value, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT);
}

function csrfField(): string
{
    $_SESSION['csrf'] ??= bin2hex(random_bytes(32));
    return '<input type="hidden" name="csrf" value="' . $_SESSION['csrf'] . '">';
}

/** Reject any POST that does not carry this session's CSRF token. */
function requireCsrf(): void
{
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
        return;
    }
    $sent = $_POST['csrf'] ?? '';
    if (!is_string($sent) || !hash_equals($_SESSION['csrf'] ?? random_bytes(32), $sent)) {
        http_response_code(403);
        exit('Your session expired or the form is invalid. Go back, reload the page and try again.');
    }
}

/** Redirect to the login page unless this is a live admin session. */
function requireAdmin(): void
{
    $valid = isset($_SESSION['admin_logged_in'])
        && $_SESSION['ip_address'] === $_SERVER['REMOTE_ADDR']
        && $_SESSION['user_agent'] === ($_SERVER['HTTP_USER_AGENT'] ?? '');
    $expired = $valid && time() - $_SESSION['last_activity'] > SESSION_TIMEOUT;
    if (!$valid || $expired) {
        session_unset();
        session_destroy();
        header('Location: index.php' . ($expired ? '?timeout=1' : ''));
        exit;
    }
    $_SESSION['last_activity'] = time();
    requireCsrf();
}

/** Pick a value from an allow-list; anything else becomes the default. */
function oneOf($value, array $allowed, string $default): string
{
    return in_array($value, $allowed, true) ? $value : $default;
}
