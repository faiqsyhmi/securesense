<?php
/** Firebase helpers: ID-token verification and Firestore user sync. */
require_once __DIR__ . '/db.php';

/** @return array{0:int,1:array} HTTP status and decoded JSON body */
function httpJson(string $url, ?string $body = null, array $headers = []): array
{
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT        => 30,
        CURLOPT_HTTPHEADER     => $headers,
    ]);
    if ($body !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, $body);
    }
    $response = curl_exec($ch);
    if ($response === false) {
        throw new RuntimeException('Could not reach Firebase: ' . curl_error($ch));
    }
    $data = json_decode($response, true);
    return [curl_getinfo($ch, CURLINFO_HTTP_CODE), is_array($data) ? $data : []];
}

/** Returns the Firebase uid the token belongs to, or null if it is not valid. */
function verifyFirebaseIdToken(string $idToken): ?string
{
    $key = config('FIREBASE_API_KEY');
    if ($key === '') {
        throw new RuntimeException('FIREBASE_API_KEY is not configured');
    }
    // Same variable the official SDKs use to target the local Auth emulator.
    $emulator = config('FIREBASE_AUTH_EMULATOR_HOST');
    $base = $emulator !== ''
        ? "http://$emulator/identitytoolkit.googleapis.com"
        : 'https://identitytoolkit.googleapis.com';
    [$status, $data] = httpJson(
        $base . '/v1/accounts:lookup?key=' . urlencode($key),
        json_encode(['idToken' => $idToken]),
        ['Content-Type: application/json']
    );
    if ($status >= 500) {
        throw new RuntimeException("Token verification unavailable (HTTP $status)");
    }
    return $status === 200 ? ($data['users'][0]['localId'] ?? null) : null;
}

function base64Url(string $raw): string
{
    return rtrim(strtr(base64_encode($raw), '+/', '-_'), '=');
}

/** Signed service-account assertion for the OAuth 2.0 JWT bearer flow. */
function serviceAccountJwt(array $account, int $now): string
{
    $input = base64Url(json_encode(['alg' => 'RS256', 'typ' => 'JWT'])) . '.' . base64Url(json_encode([
        'iss'   => $account['client_email'],
        'scope' => 'https://www.googleapis.com/auth/datastore',
        'aud'   => 'https://oauth2.googleapis.com/token',
        'iat'   => $now,
        'exp'   => $now + 3600,
    ]));
    if (!openssl_sign($input, $signature, $account['private_key'], OPENSSL_ALGO_SHA256)) {
        throw new RuntimeException('Could not sign with the service-account key');
    }
    return $input . '.' . base64Url($signature);
}

/** Convert one Firestore REST document to the shape upsertUser() expects. */
function userFromFirestoreDocument(array $doc): array
{
    $f = $doc['fields'] ?? [];
    $str = fn(string $k) => $f[$k]['stringValue'] ?? null;
    $contacts = null;
    foreach ($f['emergencyContacts']['arrayValue']['values'] ?? [] as $value) {
        $contacts[] = array_map(
            fn($v) => $v['stringValue'] ?? '',
            $value['mapValue']['fields'] ?? []
        );
    }
    return [
        'uid'               => basename($doc['name']),
        'name'              => $str('fullName') ?: $str('name'),
        'email'             => $str('email'),
        'phoneNumber'       => $str('phoneNumber'),
        'accountStatus'     => $str('accountStatus'),
        'createdAt'         => $f['createdAt']['timestampValue'] ?? null,
        'profileImageUrl'   => $str('profilePictureUrl') ?: $str('profileImageUrl'),
        'emergencyContacts' => $contacts,
    ];
}

/** Pull every user from Firestore into MySQL. */
function syncUsersFromFirestore(PDO $conn): array
{
    $path = config('FIREBASE_SERVICE_ACCOUNT');
    $account = $path !== '' && is_readable($path) ? json_decode(file_get_contents($path), true) : null;
    if (!isset($account['client_email'], $account['private_key'], $account['project_id'])) {
        throw new RuntimeException('FIREBASE_SERVICE_ACCOUNT does not point to a readable service-account key');
    }

    [$status, $token] = httpJson('https://oauth2.googleapis.com/token', http_build_query([
        'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion'  => serviceAccountJwt($account, time()),
    ]));
    if ($status !== 200 || empty($token['access_token'])) {
        throw new RuntimeException("Google rejected the service account (HTTP $status)");
    }

    $users = [];
    $pageToken = '';
    do {
        [$status, $page] = httpJson(
            "https://firestore.googleapis.com/v1/projects/{$account['project_id']}/databases/(default)/documents/users?"
                . http_build_query(array_filter(['pageSize' => 300, 'pageToken' => $pageToken])),
            null,
            ['Authorization: Bearer ' . $token['access_token']]
        );
        if ($status !== 200) {
            throw new RuntimeException("Firestore returned HTTP $status");
        }
        foreach ($page['documents'] ?? [] as $doc) {
            $users[] = userFromFirestoreDocument($doc);
        }
        $pageToken = $page['nextPageToken'] ?? '';
    } while ($pageToken !== '');

    return importUsers($conn, $users, 'firebase_web_sync');
}

function toMysqlDateTime($value): ?string
{
    if (!is_string($value) || $value === '') {
        return null;
    }
    try {
        return (new DateTime($value))->format('Y-m-d H:i:s');
    } catch (Exception $e) {
        return null;
    }
}

/** Insert or update users and record the run in sync_logs. */
function importUsers(PDO $conn, array $users, string $syncType): array
{
    // is_active is an admin decision, so a sync never overwrites it.
    $stmt = $conn->prepare('
        INSERT INTO users (uid, name, email, phone_number, account_status, created_at,
                           profile_image_url, emergency_contacts, last_login_at, last_sync_at)
        VALUES (?, ?, ?, ?, ?, COALESCE(?, NOW()), ?, ?, ?, NOW())
        ON DUPLICATE KEY UPDATE
            name = VALUES(name), email = VALUES(email), phone_number = VALUES(phone_number),
            account_status = VALUES(account_status), profile_image_url = VALUES(profile_image_url),
            emergency_contacts = VALUES(emergency_contacts),
            last_login_at = COALESCE(VALUES(last_login_at), last_login_at),
            last_sync_at = VALUES(last_sync_at)
    ');
    $synced = 0;
    foreach ($users as $user) {
        try {
            if (!is_array($user) || empty($user['uid'])) {
                throw new InvalidArgumentException('missing uid');
            }
            $stmt->execute([
                $user['uid'],
                $user['name'] ?? 'Unknown User',
                $user['email'] ?? null,
                $user['phoneNumber'] ?? null,
                $user['accountStatus'] ?? 'active',
                toMysqlDateTime($user['createdAt'] ?? null),
                $user['profileImageUrl'] ?? null,
                isset($user['emergencyContacts']) ? json_encode($user['emergencyContacts']) : null,
                toMysqlDateTime($user['lastLoginAt'] ?? null),
            ]);
            $synced++;
        } catch (PDOException | InvalidArgumentException $e) {
            error_log('User import skipped a record: ' . $e->getMessage());
        }
    }
    $total = count($users);
    $conn->prepare('INSERT INTO sync_logs (sync_type, total_records, synced_records, error_records, sync_timestamp)
                    VALUES (?, ?, ?, ?, NOW())')
         ->execute([$syncType, $total, $synced, $total - $synced]);
    return ['total' => $total, 'synced' => $synced, 'errors' => $total - $synced];
}
