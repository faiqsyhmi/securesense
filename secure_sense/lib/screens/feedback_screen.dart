import 'package:flutter/material.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  double _mood = 0; // 0: Happy, 1: Unhappy, 2: Confused
  final TextEditingController _feedbackController = TextEditingController();
  final int _maxLength = 500;
  bool _isSending = false;

  String get moodLabel {
    switch (_mood.round()) {
      case 0:
        return "Happy";
      case 1:
        return "Unhappy";
      case 2:
        return "Confused";
      default:
        return "";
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
        return const Color(0xFF6C63FF); // _primaryColor
      case 1:
        return Colors.redAccent;
      case 2:
        return const Color(0xFF00D1FF); // _accentColor
      default:
        return const Color(0xFF6C63FF);
    }
  }

  Future<void> _sendFeedback() async {
    setState(() => _isSending = true);
    // TODO: Save feedback to Firestore or send to backend
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    setState(() => _isSending = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Thank you for your feedback!')),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final Color background = const Color(0xFF1A1A2E); // _darkColor

    return Scaffold(
      appBar: AppBar(
        title: const Text('Feedback'),
        backgroundColor: background,
      ),
      backgroundColor: background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Text(
                  "How do you feel using our app?",
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.white.withOpacity(0.85),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: Icon(
                  moodIcon,
                  color: moodColor,
                  size: 60,
                ),
              ),
              const SizedBox(height: 8),
              Slider(
                value: _mood,
                min: 0,
                max: 2,
                divisions: 2,
                onChanged: (v) => setState(() => _mood = v),
                activeColor: moodColor,
                inactiveColor: Colors.white24,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: const [
                  Text("Happy", style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text("Unhappy", style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Text("Confused", style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
              const SizedBox(height: 28),
              const Text(
                "Tell us more",
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white24),
                ),
                child: TextField(
                  controller: _feedbackController,
                  maxLines: 5,
                  maxLength: _maxLength,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Type your feedback here...",
                    hintStyle: TextStyle(color: Colors.white38),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    counterStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              Center(
                child: SizedBox(
                  width: 180,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isSending ? null : _sendFeedback,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6C63FF), // _primaryColor
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      elevation: 7,
                      shadowColor: Colors.black45,
                    ),
                    child: _isSending
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : const Text(
                            "Send",
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}