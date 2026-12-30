import 'package:flutter/material.dart';
import 'package:secure_sense/services/friend_service.dart';

// Color scheme
const Color _primaryColor = Color(0xFF6C63FF);
const Color _accentColor = Color(0xFF00D1FF);
const Color _darkColor = Color(0xFF1A1A2E);

class AddFriendScreen extends StatefulWidget {
  final String userId;

  const AddFriendScreen({super.key, required this.userId});

  @override
  State<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends State<AddFriendScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Send Request'),
        backgroundColor: _darkColor,
        elevation: 0,
      ),
      backgroundColor: _darkColor,
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _emailController,
                decoration: InputDecoration(
                  labelText: 'Friend\'s Email',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'Enter email address',
                  hintStyle: const TextStyle(color: Colors.white54),
                  enabledBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Colors.white30),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: _accentColor),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                ),
                style: const TextStyle(color: Colors.white),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter an email address';
                  }
                  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isLoading ? null : _addFriend,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                          strokeWidth: 2,
                        ),
                      )
                    : const Text('Send Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addFriend() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final result = await FriendService.forCurrentUser()
          .sendRequest(_emailController.text);
      if (!mounted) return;
      final done = result == FriendRequestResult.sent ||
          result == FriendRequestResult.accepted;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(switch (result) {
          FriendRequestResult.sent =>
            'Request sent. You will be friends once they accept.',
          FriendRequestResult.accepted =>
            'They had already asked you, so you are now friends',
          FriendRequestResult.notFound => 'User not found',
          FriendRequestResult.self => 'You cannot add yourself as a friend',
          FriendRequestResult.alreadyFriends =>
            'This user is already in your friends list',
          FriendRequestResult.alreadySent =>
            'You already sent a request. It is waiting for their answer.',
        }),
      ));
      if (done) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send request: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}
