import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  double _mood = 0; // 0: Happy, 1: Unhappy, 2: Confused
  String _feedbackType = 'general';
  final TextEditingController _feedbackController = TextEditingController();
  final int _maxLength = 500;
  bool _isSending = false;
  
  // Firebase instances
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  
  // User data
  User? _currentUser;
  Map<String, dynamic>? _userData;
  bool _isLoadingUserData = true;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  // Get API base URL from .env file
  String get baseUrl {
    final url = dotenv.env['API_BASE_URL'] ?? 'http://localhost/securesense';
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  }
  
  // Load user data from Firebase
  Future<void> _loadUserData() async {
    try {
      _currentUser = _auth.currentUser;
      
      if (_currentUser == null) {
        _showSnackBar('Please login to submit feedback', isError: true);
        Navigator.pop(context);
        return;
      }

      // Get user data from Firestore
      final userDoc = await _firestore
          .collection('users')
          .doc(_currentUser!.uid)
          .get();

      if (userDoc.exists) {
        setState(() {
          _userData = userDoc.data();
          _isLoadingUserData = false;
        });
      } else {
        // If user doesn't exist in Firestore, create basic data
        setState(() {
          _userData = {
            'uid': _currentUser!.uid,
            'name': _currentUser!.displayName ?? 'Anonymous User',
            'email': _currentUser!.email ?? '',
            'phoneNumber': _currentUser!.phoneNumber ?? '',
          };
          _isLoadingUserData = false;
        });
      }
    } catch (e) {
      print('Error loading user data: $e');
      setState(() {
        _isLoadingUserData = false;
      });
      _showSnackBar('Error loading user data: ${e.toString()}', isError: true);
    }
  }
  
  String get moodLabel {
    switch (_mood.round()) {
      case 0:
        return "happy";
      case 1:
        return "unhappy";
      case 2:
        return "confused";
      default:
        return "neutral";
    }
  }

  IconData get moodIcon {
    switch (_mood.round()) {
      case 0:
        return Icons.sentiment_satisfied_alt;
      case 1:
        return Icons.sentiment_dissatisfied;
      case 2:
        return Icons.sentiment_neutral;
      default:
        return Icons.sentiment_satisfied_alt;
    }
  }

  Color get moodColor {
    switch (_mood.round()) {
      case 0:
        return const Color(0xFF10b981); // Happy - Green
      case 1:
        return const Color(0xFFef4444); // Unhappy - Red
      case 2:
        return const Color(0xFFf59e0b); // Confused - Orange
      default:
        return const Color(0xFF6C63FF);
    }
  }

  int get ratingFromMood {
    switch (_mood.round()) {
      case 0:
        return 5; // Happy = 5 stars
      case 1:
        return 2; // Unhappy = 2 stars
      case 2:
        return 3; // Confused = 3 stars
      default:
        return 3;
    }
  }

  Future<void> _sendFeedback() async {
    if (_feedbackController.text.trim().isEmpty) {
      _showSnackBar('Please enter your feedback', isError: true);
      return;
    }

    if (_currentUser == null || _userData == null) {
      _showSnackBar('User data not available. Please try again.', isError: true);
      return;
    }

    setState(() => _isSending = true);

    try {
      // Construct the full API URL
      final apiUrl = '$baseUrl/api/submit_feedback.php';
      
      print('Sending feedback to: $apiUrl'); // Debug log
      
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Access-Control-Allow-Origin': '*',
        },
        body: json.encode({
          'user_id': _currentUser!.uid, 
          'user_name': _userData!['name'] ?? _currentUser!.displayName ?? 'Anonymous User', 
          'user_email': _userData!['email'] ?? _currentUser!.email ?? '', 
          'user_phone': _userData!['phoneNumber'] ?? _currentUser!.phoneNumber ?? '', 
          'feedback_type': _feedbackType, 
          'mood': moodLabel,
          'rating': ratingFromMood,
          'message': _feedbackController.text.trim(),
          'timestamp': DateTime.now().toIso8601String(),
        }),
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          throw Exception('Request timeout. Please check your connection.');
        },
      );

      print('Response status: ${response.statusCode}'); // Debug log
      print('Response body: ${response.body}'); // Debug log

      if (response.statusCode == 200) {
        final responseData = json.decode(response.body);
        
        if (responseData['success'] == true) {
          _showSnackBar('Thank you for your feedback!', isError: false);
          
          // Clear form
          _feedbackController.clear();
          setState(() {
            _mood = 0;
            _feedbackType = 'general';
          });

          // Navigate back after delay
          await Future.delayed(const Duration(seconds: 2));
          if (mounted) Navigator.pop(context);
          
        } else {
          throw Exception(responseData['message'] ?? 'Failed to submit feedback');
        }
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }

    } catch (e) {
      print('Feedback error: $e'); // Debug log
      _showSnackBar('Failed to send feedback: ${e.toString()}', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError ? Icons.error : Icons.check_circle,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: isError ? Colors.redAccent : Colors.green,
        duration: Duration(seconds: isError ? 4 : 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color background = const Color(0xFF0f172a); // Dark background
    final Color cardColor = const Color(0xFF1e293b); // Card background
    final Color borderColor = const Color(0xFF334155); // Border color

    // Show loading screen while fetching user data
    if (_isLoadingUserData) {
      return Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          title: const Text('Feedback', style: TextStyle(color: Colors.white)),
          backgroundColor: cardColor,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Color(0xFF6C63FF)),
              SizedBox(height: 16),
              Text(
                'Loading user data...',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.feedback_outlined, color: Colors.white),
            const SizedBox(width: 8),
            const Text(
              'Feedback',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        backgroundColor: cardColor,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        centerTitle: false,
        // Debug info in app bar (remove in production)
        actions: [
          if (dotenv.env['DEBUG_MODE'] == 'true')
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  'API: ${Uri.parse(baseUrl).host}',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 10,
                  ),
                ),
              ),
            ),
        ],
      ),
      backgroundColor: background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // User Info Header
              _buildUserInfoHeader(cardColor, borderColor),
              
              const SizedBox(height: 24),

              // Header Section
              _buildHeaderSection(cardColor, borderColor),
              
              const SizedBox(height: 24),

              // Feedback Type Selection
              _buildFeedbackTypeSection(cardColor, borderColor),

              const SizedBox(height: 24),

              // Mood Selection
              _buildMoodSection(cardColor, borderColor),

              const SizedBox(height: 24),

              // Message Section
              _buildMessageSection(cardColor, borderColor),

              const SizedBox(height: 32),

              // Submit Button
              _buildSubmitButton(),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserInfoHeader(Color cardColor, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          // User Avatar
          CircleAvatar(
            radius: 24,
            backgroundColor: const Color(0xFF6C63FF).withOpacity(0.2),
            child: _userData!['profileImageUrl'] != null
                ? ClipOval(
                    child: Image.network(
                      _userData!['profileImageUrl'],
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.person,
                        color: const Color(0xFF6C63FF),
                        size: 24,
                      ),
                    ),
                  )
                : Icon(
                    Icons.person,
                    color: const Color(0xFF6C63FF),
                    size: 24,
                  ),
          ),
          const SizedBox(width: 12),
          // User Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _userData!['name'] ?? 'Anonymous User',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_userData!['email'] != null && _userData!['email'].isNotEmpty)
                  Text(
                    _userData!['email'],
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.7),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          // Online Status
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.green,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'Online',
                  style: TextStyle(
                    color: Colors.green,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSection(Color cardColor, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF6C63FF).withOpacity(0.2),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF6C63FF), width: 2),
            ),
            child: const Icon(
              Icons.feedback_outlined,
              size: 48,
              color: Color(0xFF6C63FF),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            "We Value Your Opinion",
            style: TextStyle(
              fontSize: 24,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            "Help us improve SecureSense by sharing your thoughts",
            style: TextStyle(
              fontSize: 16,
              color: Colors.white.withOpacity(0.7),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackTypeSection(Color cardColor, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.category_outlined,
                color: Color(0xFF6C63FF),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                "Feedback Type",
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _buildTypeChip('general', 'General', Icons.chat_bubble_outline),
              _buildTypeChip('bug_report', 'Bug Report', Icons.bug_report_outlined),
              _buildTypeChip('feature_request', 'Feature Request', Icons.lightbulb_outline),
              _buildTypeChip('complaint', 'Complaint', Icons.report_problem_outlined),
              _buildTypeChip('compliment', 'Compliment', Icons.thumb_up_outlined),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMoodSection(Color cardColor, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.mood_outlined,
                color: Color(0xFF6C63FF),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                "How do you feel using our app?",
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          
          // Mood Icon Display
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: moodColor.withOpacity(0.2),
              shape: BoxShape.circle,
              border: Border.all(color: moodColor, width: 3),
            ),
            child: Icon(
              moodIcon,
              color: moodColor,
              size: 40,
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Mood Label
          Text(
            moodLabel.toUpperCase(),
            style: TextStyle(
              fontSize: 16,
              color: moodColor,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          
          const SizedBox(height: 20),
          
          // Rating Stars Display
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(5, (index) {
              return Icon(
                Icons.star,
                color: index < ratingFromMood ? Colors.amber : Colors.grey.withOpacity(0.3),
                size: 24,
              );
            }),
          ),
          
          const SizedBox(height: 20),
          
          // Mood Slider
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 8,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 24),
              activeTrackColor: moodColor,
              inactiveTrackColor: Colors.white24,
              thumbColor: moodColor,
              overlayColor: moodColor.withOpacity(0.2),
            ),
            child: Slider(
              value: _mood,
              min: 0,
              max: 2,
              divisions: 2,
              onChanged: (v) => setState(() => _mood = v),
            ),
          ),
          
          // Mood Labels
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMoodLabel("😊", "Happy", 0),
              _buildMoodLabel("😞", "Unhappy", 1),
              _buildMoodLabel("😕", "Confused", 2),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMessageSection(Color cardColor, Color borderColor) {
    final Color background = const Color(0xFF0f172a);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.edit_outlined,
                color: Color(0xFF6C63FF),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                "Tell us more",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: background.withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white12),
            ),
            child: TextField(
              controller: _feedbackController,
              maxLines: 5,
              maxLength: _maxLength,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
              ),
              decoration: const InputDecoration(
                hintText: "Share your thoughts, suggestions, or report issues...",
                hintStyle: TextStyle(
                  color: Colors.white38,
                  fontSize: 14,
                ),
                border: InputBorder.none,
                contentPadding: EdgeInsets.all(16),
                counterStyle: TextStyle(
                  color: Colors.white38,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isSending ? null : _sendFeedback,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6C63FF),
          disabledBackgroundColor: Colors.grey.withOpacity(0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 8,
          shadowColor: const Color(0xFF6C63FF).withOpacity(0.3),
        ),
        child: _isSending
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    "Sending...",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ],
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.send,
                    color: Colors.white,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    "Send Feedback",
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildTypeChip(String value, String label, IconData icon) {
    final isSelected = _feedbackType == value;
    return GestureDetector(
      onTap: () => setState(() => _feedbackType = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected 
              ? const Color(0xFF6C63FF).withOpacity(0.2)
              : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected 
                ? const Color(0xFF6C63FF)
                : Colors.white24,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected 
                  ? const Color(0xFF6C63FF)
                  : Colors.white70,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected 
                    ? const Color(0xFF6C63FF)
                    : Colors.white70,
                fontWeight: isSelected 
                    ? FontWeight.w600
                    : FontWeight.normal,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoodLabel(String emoji, String label, int index) {
    final isSelected = _mood.round() == index;
    return Column(
      children: [
        Text(
          emoji,
          style: const TextStyle(fontSize: 20),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: isSelected ? moodColor : Colors.white38,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}