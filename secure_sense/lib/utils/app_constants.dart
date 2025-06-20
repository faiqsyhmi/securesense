import 'package:flutter/material.dart';

class AppConstants {
  // Private constructor to prevent instantiation
  AppConstants._();

  // App Colors
  static const Color primaryColor = Color(0xFF6C63FF);
  static const Color accentColor = Color(0xFF00D1FF);
  static const Color darkColor = Color(0xFF1A1A2E);
  static const Color dangerColor = Color(0xFFFF4757);
  static const Color successColor = Color(0xFF2ECC71);
  static const Color warningColor = Color(0xFFF39C12);
  static const Color infoColor = Color(0xFF3498DB);
  
  // Additional UI Colors
  static const Color backgroundColor = Color(0xFF16213E);
  static const Color cardColor = Color(0xFF0F3460);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFB0BEC5);
  static const Color borderColor = Color(0xFF37474F);
  
  // Gradient Colors
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryColor, accentColor],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  
  static const LinearGradient dangerGradient = LinearGradient(
    colors: [dangerColor, Color(0xFFFF6B81)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  
  static const LinearGradient darkGradient = LinearGradient(
    colors: [darkColor, backgroundColor],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // Notification Constants
  static const String notificationChannelId = 'sos_alerts';
  static const String notificationChannelName = 'SOS Alerts';
  static const String notificationChannelDescription =
      'This channel is used for SOS alert notifications.';
  
  // Additional Notification Channels
  static const String friendRequestChannelId = 'friend_requests';
  static const String friendRequestChannelName = 'Friend Requests';
  static const String friendRequestChannelDescription =
      'Notifications for friend requests and updates.';
  
  static const String locationChannelId = 'location_updates';
  static const String locationChannelName = 'Location Updates';
  static const String locationChannelDescription =
      'Notifications for location sharing and updates.';

  // App Dimensions
  static const double borderRadius = 12.0;
  static const double cardBorderRadius = 16.0;
  static const double buttonBorderRadius = 8.0;
  static const double bottomSheetBorderRadius = 25.0;
  
  // Padding & Margins
  static const double defaultPadding = 16.0;
  static const double smallPadding = 8.0;
  static const double largePadding = 24.0;
  static const double extraLargePadding = 32.0;
  
  // Animation Durations
  static const Duration shortAnimation = Duration(milliseconds: 200);
  static const Duration mediumAnimation = Duration(milliseconds: 300);
  static const Duration longAnimation = Duration(milliseconds: 500);
  static const Duration splashDuration = Duration(milliseconds: 800);
  
  // Text Styles
  static const TextStyle headingStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    color: textPrimary,
  );
  
  static const TextStyle subHeadingStyle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );
  
  static const TextStyle bodyStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.normal,
    color: textPrimary,
  );
  
  static const TextStyle captionStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.normal,
    color: textSecondary,
  );
  
  static const TextStyle buttonTextStyle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    color: textPrimary,
  );

  // App Strings
  static const String appName = 'SecureSense';
  static const String appTagline = 'Your Safety, Our Priority';
  static const String appVersion = '1.0.0';
  
  // Firebase Collections
  static const String usersCollection = 'users';
  static const String crimeReportsCollection = 'crime_reports';
  static const String alertsCollection = 'alerts';
  static const String notificationsCollection = 'notifications';
  static const String friendRequestsCollection = 'friendRequests';
  static const String friendsCollection = 'friends';
  static const String placesCollection = 'places';
  
  // Shared Preferences Keys
  static const String keyFirstTime = 'first_time';
  static const String keyUserLoggedIn = 'user_logged_in';
  static const String keyLocationPermission = 'location_permission';
  static const String keyNotificationPermission = 'notification_permission';
  static const String keyThemeMode = 'theme_mode';
  static const String keyLanguage = 'language';
  
  // API Endpoints (for your XAMPP setup)
  static const String defaultApiUrl = 'http://192.168.1.100/securesense';
  static const String importUsersEndpoint = '/admin/import-users.php';
  static const String userManagementEndpoint = '/admin/user-management.php';
  static const String dashboardEndpoint = '/admin/dashboard.php';
  
  // Map Constants
  static const double defaultZoom = 15.0;
  static const double closeZoom = 18.0;
  static const double farZoom = 12.0;
  
  // Time Constants
  static const int locationUpdateInterval = 30; // seconds
  static const int notificationTimeout = 5; // seconds
  static const int splashScreenDuration = 3; // seconds
  static const int sessionTimeout = 30; // minutes
  
  // Validation Constants
  static const int minPasswordLength = 6;
  static const int maxPasswordLength = 50;
  static const int minNameLength = 2;
  static const int maxNameLength = 50;
  static const int maxMessageLength = 500;
  
  // Emergency Numbers (customize for your region)
  static const String emergencyNumber = '911';
  static const String policeNumber = '911';
  static const String fireNumber = '911';
  static const String ambulanceNumber = '911';
  
  // Feature Flags
  static const bool enableCrashReporting = true;
  static const bool enableAnalytics = true;
  static const bool enableLocationSharing = true;
  static const bool enableFallDetection = true;
  static const bool enableOfflineMode = false;
  
  // Error Messages
  static const String networkError = 'Network connection error. Please check your internet connection.';
  static const String locationError = 'Location access denied. Please enable location services.';
  static const String permissionError = 'Required permissions not granted.';
  static const String authError = 'Authentication failed. Please try again.';
  static const String genericError = 'Something went wrong. Please try again.';
  
  // Success Messages
  static const String loginSuccess = 'Successfully logged in!';
  static const String logoutSuccess = 'Successfully logged out!';
  static const String profileUpdateSuccess = 'Profile updated successfully!';
  static const String alertSentSuccess = 'Alert sent successfully!';
  static const String friendAddedSuccess = 'Friend added successfully!';
  
  // Box Shadows
  static List<BoxShadow> get defaultShadow => [
    BoxShadow(
      color: Colors.black.withOpacity(0.1),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];
  
  static List<BoxShadow> get mediumShadow => [
    BoxShadow(
      color: Colors.black.withOpacity(0.15),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];
  
  static List<BoxShadow> get strongShadow => [
    BoxShadow(
      color: Colors.black.withOpacity(0.25),
      blurRadius: 20,
      offset: const Offset(0, 8),
    ),
  ];
  
  // Theme Data Helpers
  static ThemeData get darkTheme => ThemeData(
    primaryColor: primaryColor,
    colorScheme: const ColorScheme.dark(
      primary: primaryColor,
      secondary: accentColor,
      surface: darkColor,
      background: backgroundColor,
      error: dangerColor,
    ),
    scaffoldBackgroundColor: darkColor,
    appBarTheme: const AppBarTheme(
      backgroundColor: darkColor,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: headingStyle,
      iconTheme: IconThemeData(color: textPrimary),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: darkColor,
      selectedItemColor: accentColor,
      unselectedItemColor: textSecondary,
      showUnselectedLabels: true,
      type: BottomNavigationBarType.fixed,
    ),
    cardTheme: CardTheme(
      color: cardColor,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardBorderRadius),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: textPrimary,
        elevation: 4,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(buttonBorderRadius),
        ),
        textStyle: buttonTextStyle,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cardColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        borderSide: BorderSide(color: primaryColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(borderRadius),
        borderSide: BorderSide(color: dangerColor),
      ),
      labelStyle: const TextStyle(color: textSecondary),
      hintStyle: const TextStyle(color: textSecondary),
    ),
    visualDensity: VisualDensity.adaptivePlatformDensity,
  );
  
  // Helper Methods
  static Color getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'online':
      case 'success':
        return successColor;
      case 'warning':
      case 'pending':
        return warningColor;
      case 'error':
      case 'danger':
      case 'offline':
        return dangerColor;
      case 'info':
      default:
        return infoColor;
    }
  }
  
  static IconData getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'active':
      case 'online':
      case 'success':
        return Icons.check_circle;
      case 'warning':
      case 'pending':
        return Icons.warning;
      case 'error':
      case 'danger':
      case 'offline':
        return Icons.error;
      case 'info':
      default:
        return Icons.info;
    }
  }
  
  static Duration getAnimationDuration(String type) {
    switch (type.toLowerCase()) {
      case 'short':
        return shortAnimation;
      case 'medium':
        return mediumAnimation;
      case 'long':
        return longAnimation;
      case 'splash':
        return splashDuration;
      default:
        return mediumAnimation;
    }
  }
}