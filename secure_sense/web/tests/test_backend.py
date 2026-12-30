"""End-to-end tests for the PHP backend.

Needs PHP and an empty scratch MySQL/MariaDB database (it is WIPED):
    DB_NAME=securesense_test DB_USER=... DB_PASS=... python3 -m unittest tests/test_backend.py
"""
import http.cookiejar
import http.server
import json
import os
import re
import socket
import subprocess
import threading
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "securesense"
PASSWORD = "correct horse battery"
XSS = "<img src=x onerror=alert(1)>"


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


class FakeAuth(http.server.BaseHTTPRequestHandler):
    """Stands in for the Firebase Auth emulator: only 'good-token' is valid."""

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        ok = body.get("idToken") == "good-token"
        self.send_response(200 if ok else 400)
        self.end_headers()
        self.wfile.write(json.dumps({"users": [{"localId": "uid-1"}]} if ok else {}).encode())

    def log_message(self, *_):
        pass


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *_):
        return None


class Client:
    def __init__(self):
        self.opener = urllib.request.build_opener(
            urllib.request.ProxyHandler({}), NoRedirect,
            urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))

    def request(self, path, data=None, headers=None):
        req = urllib.request.Request(BASE + path, data, headers or {})
        try:
            res = self.opener.open(req, timeout=15)
        except urllib.error.HTTPError as err:
            res = err
        return res.status, res.read().decode(), res.headers

    def post(self, path, page=None, **fields):
        """Submit a form; with page=, first read that page's CSRF token."""
        if page:
            fields["csrf"] = re.search(r'name="csrf" value="(\w+)"', self.request(page)[1])[1]
        return self.request(path, urllib.parse.urlencode(fields).encode())

    def login(self, password=PASSWORD):
        return self.post("/admin/index.php", "/admin/index.php", username="admin", password=password)


def php(code, **env):
    return subprocess.run(["php", "-r", f"require '{ROOT}/firebase.php'; {code}"],
                          env={**ENV, **env}, capture_output=True, text=True, check=True).stdout


def sql(statement):
    return json.loads(php(f"echo json_encode(getDbConnection()->query({json.dumps(statement)})->fetchAll());"))


def execute(statement):
    php(f"getDbConnection()->exec({json.dumps(statement)});")


def setup_database(password=PASSWORD):
    return subprocess.run(["php", ROOT / "database/setup.php"], env={**ENV, "ADMIN_PASSWORD": password},
                          capture_output=True, text=True)


def setUpModule():
    global ENV, BASE, server, auth
    if not os.environ.get("DB_NAME", "").endswith("_test"):
        raise unittest.SkipTest("set DB_NAME to a scratch database ending in _test")
    auth = http.server.ThreadingHTTPServer(("127.0.0.1", 0), FakeAuth)
    threading.Thread(target=auth.serve_forever, daemon=True).start()
    ENV = {**os.environ, "FIREBASE_API_KEY": "test", "IMPORT_TOKEN": "import-secret",
           "FIREBASE_AUTH_EMULATOR_HOST": f"127.0.0.1:{auth.server_port}"}
    for table in ("admins", "login_attempts", "users", "crime_data", "feedback", "sync_logs"):
        execute(f"DROP TABLE IF EXISTS {table}")
    # A database left behind by the previous version of db.php.
    execute("CREATE TABLE users (id INT AUTO_INCREMENT PRIMARY KEY, uid VARCHAR(50) NOT NULL UNIQUE,"
            "name VARCHAR(100), email VARCHAR(100), phone_number VARCHAR(20),"
            "created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,"
            "updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP)")
    execute("INSERT INTO users (uid, name) VALUES ('legacy', 'Legacy User')")
    result = setup_database()
    assert result.returncode == 0, result.stdout + result.stderr
    port = free_port()
    BASE = f"http://127.0.0.1:{port}"
    server = subprocess.Popen(["php", "-S", f"127.0.0.1:{port}", "-t", ROOT], env=ENV,
                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(50):
        try:
            socket.create_connection(("127.0.0.1", port), 1).close()
            break
        except OSError:
            time.sleep(0.1)


def tearDownModule():
    server.terminate()
    server.wait()
    auth.shutdown()


class SetupTest(unittest.TestCase):
    def test_upgrade_keeps_data_and_is_repeatable(self):
        self.assertEqual(setup_database().returncode, 0)
        self.assertEqual(sql("SELECT name, is_active FROM users WHERE uid = 'legacy'"),
                         [{"name": "Legacy User", "is_active": 1}])

    def test_short_password_rejected(self):
        self.assertEqual(setup_database("short").returncode, 1)

    def test_not_runnable_over_http(self):
        self.assertEqual(Client().request("/database/setup.php")[0], 404)


class LoginTest(unittest.TestCase):
    def setUp(self):
        execute("DELETE FROM login_attempts")

    def test_pages_require_login(self):
        for page in ("dashboard", "analytics", "feedback", "user-management", "sync-firebase-users"):
            status, _, headers = Client().request(f"/admin/{page}.php")
            self.assertEqual((status, headers["Location"]), (302, "index.php"), page)

    def test_all_pages_render(self):
        client = Client()
        self.assertEqual(client.login()[2]["Location"], "dashboard.php")
        for page in ("dashboard", "analytics", "feedback", "user-management", "sync-firebase-users"):
            status, body, _ = client.request(f"/admin/{page}.php")
            self.assertEqual(status, 200, page)
            self.assertIn("</html>", body, page)
            self.assertNotIn("Unable to load", body, page)

    def test_lockout(self):
        for _ in range(5):
            self.assertIn("Invalid credentials", Client().login("wrong")[1])
        self.assertEqual(Client().login()[0], 429)

    def test_leaked_default_password_refused(self):
        setup_database("SecureSense@123")
        try:
            self.assertIn("no longer accepted", Client().login("SecureSense@123")[1])
        finally:
            setup_database()

    def test_logout(self):
        client = Client()
        client.login()
        client.post("/admin/logout.php", "/admin/dashboard.php")
        self.assertEqual(client.request("/admin/dashboard.php")[0], 302)


class AdminTest(unittest.TestCase):
    def setUp(self):
        execute("DELETE FROM login_attempts")
        execute("DELETE FROM users WHERE uid <> 'legacy'")
        execute("DELETE FROM feedback")
        self.client = Client()
        self.client.login()

    def test_csrf_required(self):
        user = sql("SELECT id FROM users WHERE uid = 'legacy'")[0]["id"]
        status, *_ = self.client.post("/admin/user-management.php", delete_user=1, user_id=user)
        self.assertEqual(status, 403)
        self.assertEqual(len(sql("SELECT id FROM users WHERE uid = 'legacy'")), 1)

    def test_toggle_and_delete_user(self):
        execute("INSERT INTO users (uid, name) VALUES ('temp', 'Temp')")
        user = sql("SELECT id FROM users WHERE uid = 'temp'")[0]["id"]
        page = "/admin/user-management.php"
        self.client.post(page, page, toggle_status=1, user_id=user, new_status=0)
        self.assertEqual(sql("SELECT is_active FROM users WHERE uid = 'temp'"), [{"is_active": 0}])
        self.client.post(page, page, delete_user=1, user_id=user)
        self.assertEqual(sql("SELECT id FROM users WHERE uid = 'temp'"), [])

    def test_sort_injection_ignored(self):
        injected = urllib.parse.quote("(SELECT SLEEP(3))")
        for page in ("user-management", "feedback"):
            start = time.time()
            _, body, _ = self.client.request(f"/admin/{page}.php?sort={injected}&order={injected}")
            self.assertLess(time.time() - start, 2)
            self.assertNotIn("Unable to load", body)

    def test_user_content_is_escaped(self):
        execute(f"INSERT INTO users (uid, name) VALUES ('evil', '{XSS}')")
        execute("INSERT INTO feedback (user_id, user_name, feedback_type, mood, rating, message)"
                f" VALUES ('x', '{XSS}', 'general', 'happy', 5, '{XSS}')")
        for page in ("user-management", "feedback", "dashboard"):
            self.assertNotIn("<img src=x", self.client.request(f"/admin/{page}.php")[1], page)

    def test_csv_import_validates_rows(self):
        execute("DELETE FROM crime_data")
        token = re.search(r'name="csrf" value="(\w+)"', self.client.request("/admin/dashboard.php")[1])[1]
        rows = ("state,district,category,type,date,count\n"
                "Selangor,Klang,assault,all,2020-01-01,0\n"
                "Selangor,Klang,assault,all,not-a-date,5\n"
                "Selangor,Klang,assault,all,2020-01-01,many\n")
        body = (f'--B\r\nContent-Disposition: form-data; name="csrf"\r\n\r\n{token}\r\n'
                f'--B\r\nContent-Disposition: form-data; name="crime_csv"; filename="c.csv"\r\n\r\n{rows}\r\n--B--\r\n')
        _, page, _ = self.client.request("/admin/dashboard.php", body.encode(),
                                         {"Content-Type": "multipart/form-data; boundary=B"})
        self.assertIn("1 records added", page)
        self.assertEqual(json.loads(Client().request("/api/get_crime_data.php")[1]),
                         [{"state": "Selangor", "district": "Klang", "category": "assault",
                           "type": "all", "date": "2020-01-01", "count": 0}])


class ApiTest(unittest.TestCase):
    def send(self, body, token="good-token"):
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        return Client().request("/api/submit_feedback.php", json.dumps(body).encode(), headers)[0]

    def test_feedback_uses_verified_uid(self):
        execute("DELETE FROM feedback")
        self.assertEqual(self.send({"user_id": "someone-else", "message": "R&D 👍", "rating": 9}), 200)
        self.assertEqual(sql("SELECT user_id, message, rating FROM feedback"),
                         [{"user_id": "uid-1", "message": "R&D 👍", "rating": 3}])

    def test_feedback_rejections(self):
        self.assertEqual(self.send({"message": "hi"}, token=None), 401)
        self.assertEqual(self.send({"message": "hi"}, token="forged"), 401)
        self.assertEqual(self.send({"message": "  "}), 400)
        self.assertEqual(self.send({"message": "é" * 501}), 400)
        self.assertEqual(self.send({"message": "é" * 500}), 200)

    def test_import_needs_token(self):
        body = json.dumps({"users": [{"uid": "imported", "name": "Imported"}, {"name": "no uid"}]}).encode()
        self.assertEqual(Client().request("/admin/import-users.php", body)[0], 403)
        status, text, _ = Client().request("/admin/import-users.php", body, {"X-Import-Token": "import-secret"})
        self.assertEqual(status, 200)
        self.assertEqual((json.loads(text)["synced"], json.loads(text)["errors"]), (1, 1))


class FirebaseTest(unittest.TestCase):
    def test_firestore_document_mapping(self):
        out = json.loads(php("""echo json_encode(userFromFirestoreDocument([
            'name' => 'projects/p/databases/d/documents/users/abc',
            'fields' => ['name' => ['stringValue' => 'Nick'], 'fullName' => ['stringValue' => 'Full'],
                         'email' => ['nullValue' => null],
                         'createdAt' => ['timestampValue' => '2025-01-02T03:04:05Z']]]));"""))
        self.assertEqual((out["uid"], out["name"], out["email"], out["createdAt"]),
                         ("abc", "Full", None, "2025-01-02T03:04:05Z"))

    def test_service_account_jwt_signature(self):
        out = php("""$k = openssl_pkey_new(['private_key_bits' => 2048]); openssl_pkey_export($k, $pem);
            [$h, $p, $s] = explode('.', serviceAccountJwt(['client_email' => 'a@b', 'private_key' => $pem], 100));
            echo openssl_verify("$h.$p", base64_decode(strtr($s, '-_', '+/')),
                                openssl_pkey_get_details($k)['key'], OPENSSL_ALGO_SHA256);""")
        self.assertEqual(out, "1")


if __name__ == "__main__":
    unittest.main()
