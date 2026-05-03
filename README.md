# 🛡️ SecureSense

[![Flutter](https://img.shields.io/badge/Flutter-%2302569B.svg?style=flat&logo=Flutter&logoColor=white)](https://flutter.dev)
[![Firebase](https://img.shields.io/badge/Firebase-%23039BE5.svg?style=flat&logo=Firebase&logoColor=white)](https://firebase.google.com)
[![Python](https://img.shields.io/badge/Python-%233776AB.svg?style=flat&logo=python&logoColor=white)](https://www.python.org)
[![PHP](https://img.shields.io/badge/PHP-%23777BB4.svg?style=flat&logo=php&logoColor=white)](https://www.php.net)

**SecureSense** is a comprehensive, AI-enhanced personal safety ecosystem designed to provide real-time protection, location monitoring, and emergency response. By combining cross-platform mobile technology with machine learning and a robust cloud backend, SecureSense ensures help is always just a tap—or a fall—away.

---

## ✨ Key Features

### 🚨 Smart Emergency Response
*   **Panic Button:** Instant SOS trigger to notify emergency contacts and authorities.
*   **AI Fall Detection:** Sophisticated machine learning models analyze accelerometer and gyroscope data to detect falls automatically and alert help.
*   **Alert History:** Detailed logs of all safety incidents and notifications.

### 📍 Intelligent Location Services
*   **Live Tracking:** High-precision real-time location sharing via Google Maps.
*   **Safety Circles:** Add and monitor the real-time location of friends and family for mutual peace of mind.
*   **Geofencing:** Get notified when loved ones arrive at or leave specific locations.

### 📊 Crime Analytics & Insights
*   **Trend Analysis:** Visualize crime data trends in your current or searched area.
*   **Crime Lists:** Access localized incident reports to stay informed about your surroundings.
*   **Safety Scores:** (Planned) Intelligent neighborhood safety ratings based on historical data.

### 🔒 Privacy & Security First
*   **Secure Authentication:** Powered by Firebase Auth for industry-standard security.
*   **Encrypted Storage:** All personal and location data is handled with strict privacy protocols.
*   **Account Control:** Full user autonomy, including account termination and data deletion features.

---

## 🛠️ Technology Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Frontend** | [Flutter](https://flutter.dev) | Cross-platform mobile (iOS/Android) & Desktop |
| **Backend** | [Firebase](https://firebase.google.com) | Auth, Firestore (NoSQL), Storage, Cloud Messaging |
| **AI/ML Core** | [Python](https://www.python.org/) & [Flask](https://flask.palletsprojects.com/) | Sensor data analysis & fall detection model hosting |
| **Admin Panel** | [PHP](https://www.php.net/) | Web-based user management and administrative dashboard |
| **Database** | Firestore & MySQL | Real-time app data and structured administrative data |

---

## 🚀 Getting Started

### Prerequisites
*   **Flutter SDK** (^3.6.0)
*   **Python 3.x** (for AI server)
*   **PHP 7.4+** (for admin backend)
*   **Firebase Account** with a configured project

### Installation

1.  **Clone the Repository:**
    ```bash
    git clone https://github.com/faiqsyhmi/securesense.git
    cd securesense
    ```

2.  **Setup Flutter Client:**
    ```bash
    cd secure_sense
    flutter pub get
    flutter run
    ```

3.  **Start AI Server:**
    ```bash
    cd secure_sense/ai
    pip install -r requirements.txt # If available, or install flask, numpy, joblib
    python ai_server.py
    ```

4.  **Configure Environment:**
    *   Add your `google_maps_api_key` to Android/iOS configurations.
    *   Setup Firebase `google-services.json` and `GoogleService-Info.plist`.
    *   Create a `.env` file in the root of `secure_sense/` with required API keys.

---

## 📂 Project Structure

*   **/secure_sense**: Main Flutter application codebase.
    *   `/lib`: Application logic, screens (Auth, Map, Tracking, SOS), and services.
    *   `/ai`: Python-based AI model and inference server for fall detection.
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
