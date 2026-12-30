# 🛡️ SecureSense

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=flat&logo=Flutter&logoColor=white)](https://flutter.dev)
[![Firebase](https://img.shields.io/badge/Firebase-%23039BE5.svg?style=flat&logo=Firebase&logoColor=white)](https://firebase.google.com)
[![Python](https://img.shields.io/badge/Python-%233776AB.svg?style=flat&logo=python&logoColor=white)](https://www.python.org)
[![PHP](https://img.shields.io/badge/PHP-%23777BB4.svg?style=flat&logo=php&logoColor=white)](https://www.php.net)

**SecureSense** is a comprehensive, AI-enhanced personal safety ecosystem designed to provide real-time protection, location monitoring, and emergency response. By combining cross-platform mobile technology with machine learning and a robust cloud backend, SecureSense ensures help is always just a tap—or a fall—away.

---

## ✨ Key Features

### 🚨 Smart Emergency Response
*   **Panic Button:** One tap alerts your friends with your location and shows whether each alert was delivered. It does not contact the authorities; a separate button dials 999.
*   **Fall Detection:** Runs on the phone, with no server or connection needed. A free fall, an impact and then stillness starts a 30-second countdown that sends an SOS unless cancelled.
*   **Alert History:** Detailed logs of all safety incidents and notifications.

### 📍 Intelligent Location Services
*   **Live Tracking:** High-precision real-time location sharing via Google Maps.
*   **Safety Circles:** Send friend requests to friends and family. Once they accept, you can share locations and SOS alerts. Either side can end the friendship at any time.
*   **Geofencing:** See a notice when you arrive at or leave your saved places.

### 📊 Crime Analytics & Insights
*   **Trend Analysis:** Visualize crime data trends in your current or searched area.
*   **Crime Lists:** Access localized incident reports to stay informed about your surroundings.
*   **Safety Scores:** (Planned) Intelligent neighborhood safety ratings based on historical data.

### 🔒 Privacy & Security First
*   **Secure Authentication:** Powered by Firebase Auth for industry-standard security.
*   **Consent-Based Location:** Friends see your live location only while you share it and only if you enabled it for them, or during an active SOS. Firestore rules enforce this.
*   **Account Control:** Deactivate and reactivate your account at any time.

---

## 🛠️ Technology Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Frontend** | [Flutter](https://flutter.dev) | Cross-platform mobile (iOS/Android) & Desktop |
| **Backend** | [Firebase](https://firebase.google.com) | Auth, Firestore (NoSQL), Storage, Cloud Messaging |
| **ML Experiment** | [Python](https://www.python.org/) & [Flask](https://flask.palletsprojects.com/) | Depth-camera posture model (not used by the app) |
| **Admin Panel** | [PHP](https://www.php.net/) | Web-based user management and administrative dashboard |
| **Database** | Firestore & MySQL | Real-time app data and structured administrative data |

---

## 🚀 Getting Started

### Prerequisites
*   **Flutter SDK** 3.32 or newer
*   **Python 3.10+** (only for the ML experiment)
*   **PHP 8.0+** with `pdo_mysql`, `curl` and `openssl`, and **MySQL/MariaDB** (for the admin backend)
*   **Firebase Account** with a configured project

### Installation

1.  **Clone the Repository:**
    ```bash
    git clone https://github.com/faiqsyhmi/securesense.git
    cd securesense
    ```

2.  **Deploy the Firebase rules** (the app relies on them; deploy them together with the app update):
    ```bash
    cd secure_sense
    firebase deploy --only firestore:rules,storage
    ```

3.  **Set up the PHP backend** in `secure_sense/web/securesense`:
    ```bash
    cp config.example.php config.local.php   # then edit it
    php database/setup.php                   # creates/upgrades tables, sets the admin password
    ```
    Run `setup.php` after every update too. It never deletes data.

4.  **Run the app** from `secure_sense`:
    ```bash
    cp .env.example .env   # then edit it; the build needs this file
    flutter pub get
    flutter run
    ```
    Debug builds may use an `http://` backend. Release builds need `https://`.

### Tests

From `secure_sense`:
```bash
flutter analyze && flutter test
(cd rules_test && npm install && npm test)          # Firestore rules, needs Java
(cd ai && pip install -r requirements.txt pytest && pytest)
# The scratch database is wiped:
(cd web && DB_NAME=securesense_test DB_USER=... DB_PASS=... python3 -m unittest tests/test_backend.py)
```

---

## ⚠️ Known Limitations

SecureSense is not a certified safety device. Do not rely on it as your only way to get help.

*   **SOS alerts reach a friend only while SecureSense is running on their phone.** Waking a closed app needs a server-side push (a Cloud Function), which is currently disabled.
*   **Fall detection works only while the app is running**, and its thresholds have not been validated on recordings of real falls.
*   The model in `ai/` was trained on depth-camera features, not phone sensors, so it cannot detect falls from a phone.

---

## 📂 Project Structure

*   **/secure_sense**: Main Flutter application codebase.
    *   `/lib`: Application logic, screens (Auth, Map, Tracking, SOS), and services.
    *   `/ai`: Depth-camera posture model and inference server (experiment).
    *   `/rules_test`: Tests for the Firestore security rules.
    *   `/web`: PHP-based administrative backend and landing pages.
*   **/Report**: Project documentation and research findings.
*   **/assets**: Global assets including icons and alarm sounds.

---

## 🤝 Contributing

Contributions are what make the open-source community such an amazing place to learn, inspire, and create. Any contributions you make are **greatly appreciated**.

Please see [CONTRIBUTING.md](CONTRIBUTING.md) for our code of conduct and the process for submitting pull requests.

---

## 🛡️ Security

We take security seriously. If you discover any security-related issues, please refer to our [SECURITY.md](SECURITY.md) for reporting guidelines.

---

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

## 👥 Authors & Contact

*   **Maintainer:** [faiqsyhmi](https://github.com/faiqsyhmi)
*   **Project Issues:** [GitHub Issues Page](https://github.com/faiqsyhmi/securesense/issues)

---
*Developed with ❤️ for a safer world.*
