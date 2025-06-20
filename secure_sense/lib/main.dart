import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:secure_sense/screens/feedback_screen.dart';
import 'package:secure_sense/screens/friend_add_screen.dart';
import 'package:secure_sense/screens/crime_list_screen.dart';
import 'package:secure_sense/screens/crime_trend_screen.dart';
import 'package:secure_sense/services/network_connectivity.dart';
import 'package:secure_sense/screens/notifications_screen.dart';
import 'package:secure_sense/services/firebase_options.dart';
import 'package:secure_sense/screens/alert_history_screen.dart';
import 'package:secure_sense/screens/profile_screen.dart';
import 'package:secure_sense/screens/panic_alert_screen.dart';
import 'package:secure_sense/screens/friend_tracking_screen.dart';
import 'package:secure_sense/utils/app_constants.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_styled_toast/flutter_styled_toast.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'screens/auth_screen.dart';
import 'screens/live_tracking_screen.dart';
import 'screens/saved_places_screen.dart';
import 'screens/terminate_account_screen.dart';
import 'ai/fall_detector.dart';
import 'services/notification_service.dart';

// Improved main function with better error handling
void main() async {
  // Ensure widgets are initialized
  WidgetsFlutterBinding.ensureInitialized();

  try {
    // Set preferred orientations
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

    // Setup error handling
    _setupErrorHandling();

    // Start the app with splash screen
    runApp(const DangerDetectorApp());
  } catch (e, stackTrace) {
    debugPrint('Error during app initialization: $e');
    debugPrint('Stack trace: $stackTrace');

    // Run minimal app with error state
    runApp(const ErrorApp());
  }
}

// Create a service class for Firebase initialization
class FirebaseInitializationService {
  static Future<void> initialize() async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    // Configure Firestore for better performance
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  }
}

// Create a service class for notification handling
class NotificationManager {
  static final FlutterLocalNotificationsPlugin
      _flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Future<void> initialize() async {
    await _setupFirebaseMessaging();
  }

  @pragma('vm:entry-point')
  static Future<void> firebaseMessagingBackgroundHandler(
      RemoteMessage message) async {
    await FirebaseInitializationService.initialize();
    debugPrint("Handling a background message: ${message.messageId}");
  }

  static Future<void> _setupFirebaseMessaging() async {
    final messaging = FirebaseMessaging.instance;

    // Request notification permissions
    final settings = await messaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: false,
      provisional: false,
      sound: true,
    );

    debugPrint('User granted permission: ${settings.authorizationStatus}');

    // Setup background message handler
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _initializeLocalNotifications();
    await _createNotificationChannel();
    _setupMessageListeners();
  }

  static Future<void> _initializeLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');
    const initSettings = InitializationSettings(android: androidSettings);

    await _flutterLocalNotificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) =>
          _handleNotificationTap(response.payload),
    );
  }

  static Future<void> _createNotificationChannel() async {
    const channel = AndroidNotificationChannel(
      AppConstants.notificationChannelId,
      AppConstants.notificationChannelName,
      description: AppConstants.notificationChannelDescription,
      importance: Importance.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alarm'),
    );

    await _flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  static void _setupMessageListeners() {
    // Handle foreground messages
    FirebaseMessaging.onMessage.listen(_showForegroundNotification);

    // Handle notification tap when app is in background
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('A new onMessageOpenedApp event was published!');
      _handleNotificationTap(message.data['type']);
    });

    // Handle notification that launched the app
    _handleInitialMessage();
  }

  static Future<void> _handleInitialMessage() async {
    final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      debugPrint('App launched from notification: ${initialMessage.messageId}');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleNotificationTap(initialMessage.data['type']);
      });
    }
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    final notification = message.notification;
    final android = message.notification?.android;

    if (notification != null && android != null) {
      const androidDetails = AndroidNotificationDetails(
        AppConstants.notificationChannelId,
        AppConstants.notificationChannelName,
        channelDescription: AppConstants.notificationChannelDescription,
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('alarm'),
        icon: '@mipmap/launcher_icon',
      );

      const details = NotificationDetails(android: androidDetails);

      await _flutterLocalNotificationsPlugin.show(
        notification.hashCode,
        notification.title,
        notification.body,
        details,
        payload: message.data['type'],
      );
    }
  }

  static void _handleNotificationTap(String? type) {
    if (type == 'sos' && navigatorKey.currentState != null) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        navigatorKey.currentState!.push(
          MaterialPageRoute(
            builder: (context) => NotificationsScreen(userId: user.uid),
          ),
        );
      }
    }
  }

  static Future<void> saveFCMToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'fcmToken': token}, SetOptions(merge: true));
        debugPrint('FCM Token saved: $token');
      }
    } catch (e) {
      debugPrint('Error saving FCM token: $e');
    }

    // Listen for token refresh
    FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set({'fcmToken': token}, SetOptions(merge: true));
        debugPrint('FCM Token refreshed: $token');
      } catch (e) {
        debugPrint('Error refreshing FCM token: $e');
      }
    });
  }
}

// Create a service class for permissions
class PermissionService {
  static Future<void> requestLocationPermission() async {
    try {
      final status = await Permission.locationWhenInUse.request();
      switch (status) {
        case PermissionStatus.denied:
          debugPrint('Location permission denied.');
          break;
        case PermissionStatus.granted:
          debugPrint('Location permission granted.');
          break;
        case PermissionStatus.permanentlyDenied:
          debugPrint(
              'Location permission permanently denied. Opening app settings...');
          await openAppSettings();
          break;
        default:
          break;
      }
    } catch (e) {
      debugPrint('Error requesting location permission: $e');
    }
  }
}

// Helper function for non-awaited futures
void unawaited(Future<void> future) {
  future.catchError((error, stackTrace) {
    debugPrint('Unawaited future error: $error');
    debugPrint('Stack trace: $stackTrace');
  });
}

void _setupErrorHandling() {
  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    } else {
      // Log to crash reporting service in production
      debugPrint('Flutter error: ${details.exception}');
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    if (kDebugMode) {
      debugPrint('Platform error: $error');
    }
    return true;
  };
}

Future<void> _checkInitialConnectivity() async {
  try {
    final connectivity = await NetworkConnectivity.checkConnectivity();
    debugPrint('Initial network status: $connectivity');
  } catch (e) {
    debugPrint('Error checking connectivity: $e');
  }
}

Future<void> _startFallDetectionInBackground() async {
  try {
    await compute(_initializeFallDetector, null);
  } catch (e) {
    debugPrint('Error starting fall detector: $e');
  }
}

Future<void> _initializeFallDetector(void _) async {
  try {
    final fallDetector = FallDetector();
    await fallDetector.startMonitoring();
  } catch (e) {
    debugPrint('Error initializing fall detector: $e');
  }
}

// Error app widget for initialization failures
class ErrorApp extends StatelessWidget {
  const ErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SecureSense - Error',
      home: Scaffold(
        backgroundColor: AppConstants.darkColor,
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: Colors.red,
              ),
              SizedBox(height: 16),
              Text(
                'Failed to initialize app',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Please restart the app',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Animated Splash Screen Widget
class AnimatedSplashScreen extends StatefulWidget {
  const AnimatedSplashScreen({super.key});

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _textController;
  late AnimationController _backgroundController;
  late AnimationController _shakeController; // Controller for shake effect

  late Animation<double> _logoScale;
  late Animation<double> _logoOpacity;
  late Animation<double> _textOpacity;
  late Animation<Offset> _textSlide;
  late Animation<double> _backgroundOpacity;
  late Animation<double> _shakeRotation; // Changed from translation to rotation

  bool _initializationComplete = false;
  String _currentStep = 'Initializing...';

  @override
  void initState() {
    super.initState();
    _setupAnimations();
    _startAnimationSequence();
    _initializeApp();
  }

  void _setupAnimations() {
    // Logo animation controller
    _logoController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );

    // Text animation controller
    _textController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    // Background animation controller
    _backgroundController = AnimationController(
      duration: const Duration(milliseconds: 3000),
      vsync: this,
    );

    // Shake animation controller - faster for subtle rotation
    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 400), // Faster for rotation effect
      vsync: this,
    );

    // Logo animations
    _logoScale = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _logoController,
      curve: Curves.elasticOut,
    ));

    _logoOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _logoController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeIn),
    ));

    // Changed to rotation animation - small left-right rotation
    _shakeRotation = Tween<double>(
      begin: -0.05, // Small rotation left (about 3 degrees)
      end: 0.05, // Small rotation right (about 3 degrees)
    ).animate(CurvedAnimation(
      parent: _shakeController,
      curve: Curves.easeInOut, // Smooth back-and-forth
    ));

    // Text animations
    _textOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _textController,
      curve: Curves.easeIn,
    ));

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _textController,
      curve: Curves.easeOutBack,
    ));

    // Background animation
    _backgroundOpacity = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _backgroundController,
      curve: Curves.easeInOut,
    ));
  }

  void _startAnimationSequence() async {
    // Start background animation
    _backgroundController.forward();

    // Wait a bit then start logo animation
    await Future.delayed(const Duration(milliseconds: 300));
    _logoController.forward();

    // Start shake animation after logo appears
    await Future.delayed(const Duration(milliseconds: 800));
    _startShakeAnimation();

    // Wait for logo animation to be halfway, then start text
    await Future.delayed(const Duration(milliseconds: 200));
    _textController.forward();
  }

  void _startShakeAnimation() {
    _shakeController.repeat(reverse: true);
  }

  void _stopShakeAnimation() {
    _shakeController.stop();
    _shakeController.reset();
  }

  Future<void> _initializeApp() async {
    try {
      // Load environment variables
      setState(() => _currentStep = 'Loading configuration...');
      await dotenv.load();
      await Future.delayed(const Duration(milliseconds: 500));

      // Initialize Firebase
      setState(() => _currentStep = 'Connecting to Firebase...');
      await FirebaseInitializationService.initialize();
      await Future.delayed(const Duration(milliseconds: 500));

      // Initialize notifications
      setState(() => _currentStep = 'Setting up notifications...');
      await NotificationManager.initialize();
      await Future.delayed(const Duration(milliseconds: 500));

      // Request permissions
      setState(() => _currentStep = 'Requesting permissions...');
      await PermissionService.requestLocationPermission();
      await Future.delayed(const Duration(milliseconds: 500));

      // Check connectivity
      setState(() => _currentStep = 'Checking connectivity...');
      unawaited(_checkInitialConnectivity());
      await Future.delayed(const Duration(milliseconds: 500));

      // Initialize fall detection
      setState(() => _currentStep = 'Initializing safety features...');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_startFallDetectionInBackground());
      });
      await Future.delayed(const Duration(milliseconds: 500));

      setState(() => _currentStep = 'Almost ready...');
      await Future.delayed(const Duration(milliseconds: 500));

      // Ensure minimum splash duration
      setState(() => _currentStep = 'Welcome to SecureSense!');
      await Future.delayed(const Duration(milliseconds: 1000));

      setState(() {
        _initializationComplete = true;
      });

      // Stop shake animation when complete
      _stopShakeAnimation();

      // Navigate to main app after a short delay
      await Future.delayed(const Duration(milliseconds: 500));
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const AuthWrapper(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
              return FadeTransition(
                opacity: animation,
                child: child,
              );
            },
            transitionDuration: const Duration(milliseconds: 800),
          ),
        );
      }
    } catch (e, stackTrace) {
      debugPrint('Error during app initialization: $e');
      debugPrint('Stack trace: $stackTrace');

      setState(() => _currentStep = 'Initialization failed');
      _stopShakeAnimation();
      await Future.delayed(const Duration(milliseconds: 1000));

      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ErrorApp()),
        );
      }
    }
  }

  @override
  void dispose() {
    _logoController.dispose();
    _textController.dispose();
    _backgroundController.dispose();
    _shakeController.dispose(); // Dispose shake controller
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.darkColor,
      body: AnimatedBuilder(
        animation: Listenable.merge([
          _logoController,
          _textController,
          _backgroundController,
          _shakeController, // Add shake controller to animation listener
        ]),
        builder: (context, child) {
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppConstants.darkColor,
                  AppConstants.primaryColor
                      .withOpacity(0.1 * _backgroundOpacity.value),
                  AppConstants.accentColor
                      .withOpacity(0.05 * _backgroundOpacity.value),
                ],
              ),
            ),
            child: Stack(
              children: [
                // Animated background particles
                ...List.generate(20, (index) => _buildParticle(index)),

                // Main content
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Animated logo - UPDATED: Only logo image rotates slightly
                      Transform.scale(
                        scale: _logoScale.value,
                        child: Opacity(
                          opacity: _logoOpacity.value,
                          child: Container(
                            width: 140,
                            height: 140,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  AppConstants.primaryColor.withOpacity(0.8),
                                  AppConstants.accentColor.withOpacity(0.8),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppConstants.primaryColor
                                      .withOpacity(0.3),
                                  blurRadius: 20,
                                  spreadRadius: 5,
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: ClipOval(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    // ONLY the image rotates, not the containers
                                    child: Transform.rotate(
                                      angle: _shakeRotation
                                          .value, // Small rotation
                                      child: Image.asset(
                                        'assets/icons/secure_sense_logo.png',
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.contain,
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                          return Transform.rotate(
                                            angle: _shakeRotation.value,
                                            child: const Icon(
                                              Icons.security,
                                              size: 60,
                                              color: Colors.white,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 40),

                      // Animated app name
                      SlideTransition(
                        position: _textSlide,
                        child: FadeTransition(
                          opacity: _textOpacity,
                          child: const Text(
                            'SecureSense',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Animated tagline
                      SlideTransition(
                        position: _textSlide,
                        child: FadeTransition(
                          opacity: _textOpacity,
                          child: Text(
                            'Your Safety, Our Priority',
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.white.withOpacity(0.7),
                              letterSpacing: 1.0,
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 80),

                      // Loading indicator and status
                      if (!_initializationComplete) ...[
                        SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            valueColor: AlwaysStoppedAnimation(
                              AppConstants.accentColor
                                  .withOpacity(_textOpacity.value),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        FadeTransition(
                          opacity: _textOpacity,
                          child: Text(
                            _currentStep,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white.withOpacity(0.6),
                            ),
                          ),
                        ),
                      ] else ...[
                        // Success indicator
                        FadeTransition(
                          opacity: _textOpacity,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.green.withOpacity(0.2),
                              border: Border.all(
                                color: Colors.green,
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.check,
                              color: Colors.green,
                              size: 24,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        FadeTransition(
                          opacity: _textOpacity,
                          child: Text(
                            _currentStep,
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.green.withOpacity(0.8),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildParticle(int index) {
    final random = index * 0.1;
    return Positioned(
      left: (index % 4) * (MediaQuery.of(context).size.width / 4) + random * 50,
      top:
          (index % 5) * (MediaQuery.of(context).size.height / 5) + random * 100,
      child: AnimatedBuilder(
        animation: _backgroundController,
        builder: (context, child) {
          return Opacity(
            opacity: (_backgroundOpacity.value * 0.3).clamp(0.0, 0.3),
            child: Container(
              width: 4 + random * 6,
              height: 4 + random * 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: [
                  AppConstants.primaryColor,
                  AppConstants.accentColor,
                  Colors.white,
                ][index % 3],
              ),
            ),
          );
        },
      ),
    );
  }
}

class DangerDetectorApp extends StatelessWidget {
  const DangerDetectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SecureSense',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      navigatorKey: NotificationManager.navigatorKey,
      home: const AnimatedSplashScreen(), // Start with splash screen
    );
  }

  ThemeData _buildTheme() {
    return ThemeData(
      primaryColor: AppConstants.primaryColor,
      colorScheme: const ColorScheme.dark(
        primary: AppConstants.primaryColor,
        secondary: AppConstants.accentColor,
        surface: AppConstants.darkColor,
        background: AppConstants.darkColor,
      ),
      scaffoldBackgroundColor: AppConstants.darkColor,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppConstants.darkColor,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppConstants.darkColor,
        selectedItemColor: AppConstants.accentColor,
        unselectedItemColor: Colors.white54,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }
}

// Separate auth wrapper for cleaner code
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingScreen();
        }

        if (snapshot.hasError) {
          return ErrorScreen(error: snapshot.error.toString());
        }

        if (snapshot.hasData) {
          return const HomePage();
        }

        return const AuthScreen();
      },
    );
  }
}

// Separate loading screen widget
class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.darkColor,
      body: const Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation(AppConstants.accentColor),
        ),
      ),
    );
  }
}

// Separate error screen widget
class ErrorScreen extends StatelessWidget {
  final String error;

  const ErrorScreen({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.darkColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline,
              size: 64,
              color: Colors.red,
            ),
            const SizedBox(height: 16),
            const Text(
              'An error occurred',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ...existing code...
// (Keep all the existing HomePage, NotificationManager, and other classes unchanged)

// Updated HomePage with better state management
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  String _connectionStatus = 'Unknown';

  // Use a single subscription manager
  final List<StreamSubscription> _subscriptions = [];

  int _unreadNotifications = 0;

  List<Widget> get _screens {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.uid == null) {
      return [const ErrorScreen(error: 'User not authenticated')];
    }

    final userId = user!.uid;
    return [
      LiveTrackingScreen(userId: userId),
      SavedPlacesScreen(userId: userId),
      PanicAlertScreen(userId: userId),
      AlertHistoryScreen(userId: userId),
      ProfileScreen(userId: userId),
    ];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeScreen();
  }

  Future<void> _initializeScreen() async {
    await _checkConnectivity();
    _setupListeners();
    unawaited(_checkFriendsAndShowAlert());
    unawaited(NotificationManager.saveFCMToken());
  }

  void _setupListeners() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Connectivity subscription
    _subscriptions.add(
      NetworkConnectivity.listenToConnectivityChanges().listen(
        _handleConnectivityChange,
        onError: (error) => debugPrint('Connectivity error: $error'),
      ),
    );

    // Friend requests subscription
    _subscriptions.add(
      FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('friendRequests')
          .snapshots()
          .listen(
            (_) => setState(() {}),
            onError: (error) => debugPrint('Friend requests error: $error'),
          ),
    );

    // Notifications subscription
    _subscriptions.add(
      FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('notifications')
          .where('read', isEqualTo: false)
          .snapshots()
          .listen(
        (snapshot) {
          if (mounted) {
            setState(() {
              _unreadNotifications = snapshot.docs.length;
            });
          }
        },
        onError: (error) => debugPrint('Notifications error: $error'),
      ),
    );

    // Initialize notification listener
    NotificationService.initializeNotificationListener(user.uid);
  }

  void _handleConnectivityChange(String connectionStatus) {
    if (!mounted) return;

    setState(() {
      _connectionStatus = connectionStatus;
    });

    if (_connectionStatus == 'No Internet Connection') {
      _showConnectivitySnackBar();
    }
  }

  void _showConnectivitySnackBar() {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('You are offline!'),
        backgroundColor: AppConstants.dangerColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    );
  }

  Future<void> _checkConnectivity() async {
    try {
      final connectivity = await NetworkConnectivity.checkConnectivity();
      if (mounted) {
        setState(() {
          _connectionStatus = connectivity;
        });
      }
    } catch (e) {
      debugPrint('Error checking connectivity: $e');
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openNotifications() {
    final userId = FirebaseAuth.instance.currentUser?.uid;
    if (userId == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(userId: userId),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_checkConnectivity());
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        // No specific action needed for these states
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      appBar: _buildAppBar(),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: _screens[_selectedIndex],
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: const Text('SecureSense'),
      actions: [
        _buildNotificationButton(),
        IconButton(
          icon: const Icon(Icons.menu_rounded),
          onPressed: _openMenu,
          tooltip: 'Open Menu',
        ),
      ],
    );
  }

  Widget _buildNotificationButton() {
    return Stack(
      children: [
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          onPressed: _openNotifications,
          tooltip: 'Open Notifications',
        ),
        if (_unreadNotifications > 0)
          Positioned(
            right: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(
                minWidth: 10,
                minHeight: 10,
              ),
              child: Text(
                '$_unreadNotifications',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            spreadRadius: 5,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        child: BottomNavigationBar(
          currentIndex: _selectedIndex,
          onTap: _onItemTapped,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppConstants.accentColor,
          unselectedItemColor: Colors.white54,
          backgroundColor: AppConstants.darkColor,
          elevation: 0,
          items: _buildNavigationItems(),
        ),
      ),
    );
  }

  List<BottomNavigationBarItem> _buildNavigationItems() {
    return [
      _buildNavItem(Icons.location_on_outlined, Icons.location_on, 'Track', 0),
      _buildNavItem(Icons.place_outlined, Icons.place, 'Places', 1),
      BottomNavigationBarItem(
        icon: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [AppConstants.dangerColor, Color(0xFFFF6B81)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppConstants.dangerColor.withOpacity(0.4),
                spreadRadius: 2,
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.warning_amber_rounded, color: Colors.white),
        ),
        label: 'SOS',
      ),
      _buildNavItem(Icons.history_outlined, Icons.history, 'History', 3),
      _buildNavItem(Icons.person_outline, Icons.person, 'Profile', 4),
    ];
  }

  BottomNavigationBarItem _buildNavItem(
    IconData inactiveIcon,
    IconData activeIcon,
    String label,
    int index,
  ) {
    final isSelected = _selectedIndex == index;
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isSelected
              ? AppConstants.primaryColor.withOpacity(0.2)
              : Colors.transparent,
        ),
        child: Icon(inactiveIcon),
      ),
      activeIcon: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: AppConstants.primaryColor.withOpacity(0.2),
        ),
        child: Icon(activeIcon),
      ),
      label: label,
    );
  }

  void _openMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _buildMenuBottomSheet(),
    );
  }

  Widget _buildMenuBottomSheet() {
    return Container(
      decoration: BoxDecoration(
        color: AppConstants.darkColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 20,
            spreadRadius: 5,
          ),
        ],
      ),
      padding: const EdgeInsets.only(top: 20, bottom: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white30,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          ..._buildMenuItems(),
        ],
      ),
    );
  }

  List<Widget> _buildMenuItems() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return [];

    return [
      _buildMenuOption(
        icon: Icons.people_alt_outlined,
        label: 'Track Friends',
        onTap: () => _navigateToScreen(
          FriendTrackingScreen(userId: user.uid),
        ),
      ),
      _buildMenuOption(
        icon: Icons.bar_chart_outlined,
        label: 'Crime Reports',
        onTap: () => _navigateToScreen(const CrimeListScreen()),
      ),
      _buildMenuOption(
        icon: Icons.show_chart_outlined,
        label: 'Crime Trends',
        onTap: () => _navigateToScreen(CrimeTrendScreen()),
      ),
      _buildMenuOption(
        icon: Icons.feedback_outlined,
        label: 'Feedback',
        onTap: () => _navigateToScreen(const FeedbackScreen()),
      ),
      _buildMenuOption(
        icon: Icons.share,
        label: 'Share App',
        onTap: () {
          Navigator.pop(context);
          Share.share(
            'Check out SecureSense for safety and alerts! \n',
            subject: 'Try SecureSense App',
          );
        },
      ),
      _buildMenuOption(
        icon: Icons.delete_outline,
        label: 'Terminate Account',
        color: AppConstants.dangerColor,
        onTap: () => _navigateToScreen(
          TerminateAccountScreen(userId: user.uid),
        ),
      ),
      _buildMenuOption(
        icon: Icons.logout_outlined,
        label: 'Logout',
        onTap: () {
          Navigator.pop(context);
          Future.delayed(const Duration(milliseconds: 300), _confirmLogout);
        },
      ),
    ];
  }

  void _navigateToScreen(Widget screen) {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  Widget _buildMenuOption({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = Colors.white,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppConstants.primaryColor.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color),
      ),
      title: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
    );
  }

  Future<void> _confirmLogout() async {
    if (!mounted) return;

    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (shouldLogout == true && mounted) {
      await _logout();
    }
  }

  Future<void> _logout() async {
    try {
      await FirebaseAuth.instance.signOut();
      await GoogleSignIn().signOut();
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
        (route) => false,
      );

      _showToast('Successfully logged out');
    } catch (e) {
      _showToast('Logout failed: $e');
    }
  }

  void _showToast(String message) {
    if (mounted) {
      showToast(
        message,
        context: context,
        backgroundColor: Colors.red,
        textStyle: const TextStyle(color: Colors.white),
        duration: const Duration(seconds: 3),
      );
    }
  }

  Future<void> _checkFriendsAndShowAlert() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;

    try {
      final friendsSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('friends')
          .get();

      if (friendsSnapshot.docs.isEmpty && mounted) {
        _showAddFriendsDialog();
      }
    } catch (e) {
      debugPrint('Error checking friends: $e');
    }
  }

  void _showAddFriendsDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('No Friends Added'),
        content: const Text(
          'You don\'t have any friends added yet. Would you like to add some friends to share your location with?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Not Now'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              final user = FirebaseAuth.instance.currentUser;
              if (user != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddFriendScreen(userId: user.uid),
                  ),
                );
              }
            },
            child: const Text('Add Friends'),
          ),
        ],
      ),
    );
  }
}
