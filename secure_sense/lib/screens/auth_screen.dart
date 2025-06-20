import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_styled_toast/flutter_styled_toast.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:pin_code_fields/pin_code_fields.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _phoneNumberController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  // IMPROVEMENT: Centralized loading state for all async operations
  bool _isLoading = false;

  String? _verificationId;
  bool _isOtpScreenVisible = false;
  bool _canResendOTP = false;
  int _remainingTime = 0;
  Timer? _countdownTimer;

  late final String _termsUrl;
  late final String _privacyUrl;

  @override
  void initState() {
    super.initState();
    // Ensure you have a .env file at the root of your project with these keys
    _termsUrl = dotenv.env['TERMS_URL'] ?? '';
    _privacyUrl = dotenv.env['PRIVACY_URL'] ?? '';
  }

  // Color scheme
  final Color _primaryColor = const Color(0xFF6C63FF);
  final Color _accentColor = const Color(0xFF00D1FF);
  final Color _darkColor = const Color(0xFF1A1A2E);

  /// Checks if a deactivated account exists and prompts for reactivation.
  Future<void> _checkAndReactivateAccount(String userId) async {
    try {
      final userDoc = await _firestore
          .collection('users')
          .doc(userId)
          .get()
          .timeout(const Duration(seconds: 10));

      if (userDoc.exists &&
          userDoc.data()?['accountStatus'] == 'deactivated') {
        final reactivate = await _showReactivationDialog();
        if (reactivate == true) {
          await _reactivateAccount(userId);
        } else {
          await _auth.signOut();
          _showStyledToast(
              'You can reactivate your account anytime by signing in again.');
        }
      }
    } on TimeoutException {
      _showToast('Connection timeout. Please check your internet and try again.');
    } catch (e) {
      debugPrint('Error checking account status: $e');
      _showToast('Error checking account status. Please try again.');
    }
  }

  /// Shows a dialog to confirm account reactivation.
  Future<bool?> _showReactivationDialog() async {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.refresh, color: Colors.green, size: 48),
        ),
        title: const Text('Welcome Back!',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            textAlign: TextAlign.center),
        content: const Text(
            'Your account was temporarily deactivated. Would you like to reactivate it now?',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Maybe Later'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Reactivate',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  /// Reactivates a user's account.
  Future<void> _reactivateAccount(String userId) async {
    setState(() => _isLoading = true);
    try {
      final batch = _firestore.batch();
      final userDocRef = _firestore.collection('users').doc(userId);
      batch.update(userDocRef, {
        'accountStatus': 'active',
        'reactivatedAt': FieldValue.serverTimestamp(),
        'isActive': true,
        'status': 'online',
      });

      await batch.commit().timeout(const Duration(seconds: 15));
      _showStyledToast('Account reactivated successfully! Welcome back!');
    } on TimeoutException {
      _showToast(
          'Reactivation timeout. Please try signing in again.');
    } catch (e) {
      debugPrint('Error reactivating account: $e');
      _showToast('Failed to reactivate account. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Handles user creation or update in Firestore after a successful login.
  Future<void> _handleUserLogin(UserCredential userCredential) async {
    final user = userCredential.user;
    if (user == null) return;

    try {
      final userDocRef = _firestore.collection('users').doc(user.uid);
      final userDoc = await userDocRef.get().timeout(const Duration(seconds: 10));

      if (!userDoc.exists) {
        // New user: create document
        String? fcmToken = await FirebaseMessaging.instance.getToken();
        await userDocRef.set({
          'uid': user.uid,
          'name': user.displayName ?? 'User',
          'email': user.email,
          'phoneNumber': user.phoneNumber,
          'accountStatus': 'active',
          'isActive': true,
          'status': 'online',
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'fcmToken': fcmToken,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 15));
      } else {
        // Existing user: check for reactivation and update token
        await _checkAndReactivateAccount(user.uid);
        String? fcmToken = await FirebaseMessaging.instance.getToken();
        if (fcmToken != null) {
          await userDocRef.update({'fcmToken': fcmToken, 'updatedAt': FieldValue.serverTimestamp()});
        }
      }
      _navigateToHome();
    } on TimeoutException {
      _showToast('Connection timeout. Please check your internet and try again.');
    } catch (e) {
      _showToast('Failed to handle user login: $e');
    }
  }

  /// Launches a URL, used for Terms and Privacy Policy.
  Future<void> _launchURL(String url, String cacheKey) async {
    if (url.isEmpty) {
      _showToast('URL is not configured.');
      return;
    }
    try {
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        _showToast('Could not open link');
      }
    } catch (e) {
      debugPrint('Error launching URL: $e');
      if (mounted) _showToast('Could not open link');
    }
  }

  /// Handles Google Sign-In flow.
  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final googleSignIn = GoogleSignIn(scopes: ['email']);
      await googleSignIn.signOut(); // Ensure a clean sign-in flow

      final googleUser = await googleSignIn.signIn().timeout(const Duration(seconds: 30));
      if (googleUser == null) {
        _showToast('Google sign-in was canceled.');
        return;
      }

      final googleAuth = await googleUser.authentication.timeout(const Duration(seconds: 15));
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
        accessToken: googleAuth.accessToken,
      );

      final userCredential = await _auth.signInWithCredential(credential).timeout(const Duration(seconds: 15));
      await _handleUserLogin(userCredential);
    } on TimeoutException {
      _showToast('Sign-in timeout. Please try again.');
    } catch (e) {
      _showToast('Google sign-in failed. Please try again.');
      debugPrint('Google Sign-In Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Sends an OTP to the provided phone number.
  Future<void> _sendOTP() async {
    final rawPhone = _phoneNumberController.text.trim();
    if (rawPhone.length < 9) {
      _showToast('Please enter a valid phone number.');
      return;
    }
    final phoneNumber = '+6$rawPhone';

    setState(() => _isLoading = true);
    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: const Duration(seconds: 100),
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            final userCredential = await _auth.signInWithCredential(credential);
            await _handleUserLogin(userCredential);
          } catch (e) {
            _showToast('Auto-verification failed: $e');
          } finally {
             if (mounted) setState(() => _isLoading = false);
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          _showToast('Verification failed: ${e.message}');
          if (mounted) setState(() => _isLoading = false);
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() {
            _verificationId = verificationId;
            _isOtpScreenVisible = true;
            _canResendOTP = false;
            _isLoading = false;
          });
          _startTimer();
          _showStyledToast('OTP sent to $phoneNumber');
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          if (!mounted) return;
          setState(() => _verificationId = verificationId);
        },
      );
    } catch (e) {
      _showStyledToast('Failed to send OTP: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Verifies the entered OTP.
  Future<void> _verifyOTP() async {
    final otp = _otpController.text.trim();
    if (otp.length != 6) {
      _showStyledToast('Please enter a 6-digit OTP.');
      return;
    }
    if (_verificationId == null) {
      _showStyledToast('Verification ID is missing. Please try again.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      final userCredential = await _auth.signInWithCredential(credential).timeout(const Duration(seconds: 15));
      await _handleUserLogin(userCredential);
    } on TimeoutException {
      _showStyledToast('Verification timeout. Please try again.');
    } on FirebaseAuthException catch (e) {
      if (e.code == 'invalid-verification-code') {
        _showStyledToast('Invalid OTP. Please try again.');
        _otpController.clear(); // IMPROVEMENT: Just clear OTP, don't reset view
      } else {
        _showStyledToast('Verification failed: ${e.message}');
      }
    } catch (e) {
      _showStyledToast('An unexpected error occurred: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Resets the OTP state when the timer expires.
  void _resetVerificationState() {
    if (!mounted) return;
    setState(() {
      _canResendOTP = true;
      _remainingTime = 0;
    });
    _showStyledToast('OTP expired. Please request a new one.');
  }

  /// Starts the countdown timer for OTP expiry.
  void _startTimer() {
    _countdownTimer?.cancel();
    _remainingTime = 100;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingTime == 0) {
        timer.cancel();
        _resetVerificationState();
      } else {
        setState(() => _remainingTime--);
      }
    });
  }

  /// Navigates to the HomePage.
  void _navigateToHome() {
    _countdownTimer?.cancel();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    }
  }

  /// Shows a red toast for errors.
  void _showToast(String message) {
    if (mounted) {
      showToast(message, context: context,
          backgroundColor: Colors.red,
          textStyle: const TextStyle(color: Colors.white));
    }
  }

  /// Shows a green toast for success messages.
  void _showStyledToast(String message) {
    if (mounted) {
      showToast(message, context: context,
          backgroundColor: Colors.green,
          textStyle: const TextStyle(color: Colors.white));
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _phoneNumberController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Scaffold(
      backgroundColor: _darkColor,
      body: Stack(
        children: [
          // Background decorations
          _buildBackgroundDecor(size),
          // Main content
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildHeader(),
                  const SizedBox(height: 30),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _isOtpScreenVisible
                        ? _buildOtpInput()
                        : _buildPhoneNumberInput(),
                  ),
                  const SizedBox(height: 25),
                  _buildSocialAuth(),
                  const SizedBox(height: 40),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // IMPROVEMENT: UI broken down into smaller, readable methods
  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _primaryColor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Image.asset('assets/icons/secure_sense_logo.png', width: 35),
            ),
            const SizedBox(width: 10),
            const Text("SecureSense", style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
        const SizedBox(height: 30),
        Text('Welcome Back', style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white, height: 1.2)),
        Text('Sign in to continue', style: TextStyle(fontSize: 16, color: Colors.white.withOpacity(0.7))),
      ],
    );
  }

  Widget _buildPhoneNumberInput() {
    return Column(
      key: const ValueKey('phone-input'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mobile Number', style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.8), fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('+6', style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 16)),
              ),
              Expanded(
                child: TextField(
                  controller: _phoneNumberController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(color: Colors.white),
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
                  decoration: InputDecoration(
                    hintText: '0123456789',
                    hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading ? null : _sendOTP,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _isLoading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Continue', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _buildOtpInput() {
    return Column(
      key: const ValueKey('otp-input'),
      children: [
        Text('Verification Code', style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.8), fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        PinCodeTextField(
          appContext: context,
          length: 6,
          controller: _otpController,
          keyboardType: TextInputType.number,
          animationType: AnimationType.fade,
          textStyle: const TextStyle(color: Colors.white),
          pinTheme: PinTheme(
            shape: PinCodeFieldShape.box,
            borderRadius: BorderRadius.circular(8),
            fieldHeight: 50,
            fieldWidth: 45,
            activeFillColor: Colors.white.withOpacity(0.05),
            inactiveFillColor: Colors.white.withOpacity(0.05),
            selectedFillColor: _primaryColor.withOpacity(0.2),
            inactiveColor: Colors.transparent,
            selectedColor: _primaryColor,
            activeColor: _primaryColor,
          ),
          enableActiveFill: true,
          onChanged: (_) {},
        ),
        const SizedBox(height: 12),
        Text(
          _remainingTime > 0 ? 'Code expires in $_remainingTime seconds' : 'Code expired',
          style: TextStyle(fontSize: 14, color: _remainingTime > 0 ? _accentColor : Colors.red[400]),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isLoading || _remainingTime == 0 ? null : _verifyOTP,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryColor,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _isLoading
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Verify Code', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
        if (_canResendOTP)
          TextButton(
            onPressed: _isLoading ? null : _sendOTP,
            child: Text('Resend Code', style: TextStyle(color: _accentColor, fontWeight: FontWeight.bold)),
          ),
      ],
    );
  }

  Widget _buildSocialAuth() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: Colors.white.withOpacity(0.1))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('or continue with', style: TextStyle(color: Colors.white.withOpacity(0.6))),
            ),
            Expanded(child: Divider(color: Colors.white.withOpacity(0.1))),
          ],
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isLoading ? null : _signInWithGoogle,
            icon: Image.asset('assets/icons/google_logo.png', height: 24),
            label: const Text("Google", style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.w500)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              side: BorderSide(color: Colors.white.withOpacity(0.2)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    return Text.rich(
      TextSpan(
        text: "By continuing, you agree to our ",
        style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.6)),
        children: [
          TextSpan(
            text: "Terms",
            style: TextStyle(color: _accentColor, fontWeight: FontWeight.bold),
            recognizer: TapGestureRecognizer()..onTap = () => _launchURL(_termsUrl, 'terms_ip_cache'),
          ),
          const TextSpan(text: " and "),
          TextSpan(
            text: "Privacy Policy",
            style: TextStyle(color: _accentColor, fontWeight: FontWeight.bold),
            recognizer: TapGestureRecognizer()..onTap = () => _launchURL(_privacyUrl, 'privacy_ip_cache'),
          ),
          const TextSpan(text: "."),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildBackgroundDecor(Size size) {
    return Stack(
      children: [
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment.topRight,
                radius: 1.5,
                colors: [_primaryColor.withOpacity(0.15), Colors.transparent],
                stops: const [0.1, 0.8],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -size.width * 0.3,
          left: -size.width * 0.2,
          child: Container(
            width: size.width * 0.8,
            height: size.width * 0.8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [_accentColor.withOpacity(0.15), Colors.transparent],
                stops: const [0.1, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }
}