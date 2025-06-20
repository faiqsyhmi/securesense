import 'dart:async';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

// Constants for timeouts and settings for better maintainability
class _ProfileScreenConfig {
  static const Duration cacheTimeout = Duration(seconds: 5);
  static const Duration serverTimeoutShort = Duration(seconds: 8);
  static const Duration serverTimeoutMedium = Duration(seconds: 15);
  static const Duration serverTimeoutLong = Duration(seconds: 30);
  static const Duration phoneVerificationTimeout = Duration(seconds: 60);
  static const Duration imageUploadTimeout = Duration(minutes: 2);
  static const double imageMaxWidth = 512;
  static const double imageMaxHeight = 512;
  static const int imageQuality = 70;
}

class ProfileScreen extends StatefulWidget {
  final String userId;

  const ProfileScreen({required this.userId, super.key});

  @override
  ProfileScreenState createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  // Controllers
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  // State variables
  bool _isLoading = true;
  bool _isUploadingImage = false;
  bool _isEditingUsername = false;
  bool _isPhoneVerificationVisible = false;
  bool _isVerifyingPhone = false;
  bool _isDirty = false; // To track unsaved changes

  String? _profilePictureUrl;
  String? _verificationId;
  String? _originalPhoneNumber;
  String? _pendingPhoneNumber;

  Timer? _countdownTimer;
  int _remainingTime = 0;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    // Add listeners to detect changes
    _usernameController.addListener(_markAsDirty);
    _fullNameController.addListener(_markAsDirty);
  }

  @override
  void dispose() {
    // Remove listeners to prevent memory leaks
    _usernameController.removeListener(_markAsDirty);
    _fullNameController.removeListener(_markAsDirty);

    // Dispose all controllers
    _emailController.dispose();
    _phoneController.dispose();
    _usernameController.dispose();
    _fullNameController.dispose();
    _otpController.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _markAsDirty() {
    if (!_isDirty) {
      setState(() => _isDirty = true);
    }
  }

  Future<void> _loadUserData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception("User not authenticated.");
      }

      // Set initial data from Firebase Auth
      _emailController.text = currentUser.email ?? '';
      _profilePictureUrl = currentUser.photoURL;

      // Load additional data from Firestore with a cache-first strategy
      DocumentSnapshot userDoc;
      try {
        userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .get(const GetOptions(source: Source.cache))
            .timeout(_ProfileScreenConfig.cacheTimeout);
      } catch (_) {
        // If cache fails or times out, get from server
        userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.userId)
            .get()
            .timeout(_ProfileScreenConfig.serverTimeoutShort);
      }

      if (userDoc.exists && mounted) {
        final userData = userDoc.data() as Map<String, dynamic>?;
        if (userData != null) {
          // Override with Firestore data if available
          _usernameController.text =
              userData['username'] ?? currentUser.displayName ?? '';
          _fullNameController.text =
              userData['fullName'] ?? currentUser.displayName ?? '';
          _phoneController.text = userData['phoneNumber'] ?? '';
          _originalPhoneNumber = userData['phoneNumber'];
          _profilePictureUrl =
              userData['profilePictureUrl'] ?? currentUser.photoURL;
        }
      }
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Loading timeout. Please check your connection.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed to load data: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isDirty = false; // Reset dirty flag after loading
        });
      }
    }
  }

  Future<void> _verifyPhoneNumber(String phoneNumber) async {
    if (phoneNumber.isEmpty) return;
    setState(() => _isVerifyingPhone = true);

    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phoneNumber,
        timeout: _ProfileScreenConfig.phoneVerificationTimeout,
        verificationCompleted: (PhoneAuthCredential credential) async {
          if (mounted) await _handlePhoneVerificationSuccess();
        },
        verificationFailed: (FirebaseAuthException e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Verification failed: ${e.message}')),
            );
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          if (mounted) {
            setState(() {
              _verificationId = verificationId;
              _isPhoneVerificationVisible = true;
              _remainingTime = 60;
            });
            _startCountdown();
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sending verification code: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isVerifyingPhone = false);
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingTime > 0) {
        setState(() => _remainingTime--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _verifyOTP(String otp) async {
    if (_verificationId == null || otp.length != 6) return;

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      await FirebaseAuth.instance.currentUser?.updatePhoneNumber(credential);
      await _handlePhoneVerificationSuccess();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Invalid OTP. Please try again. Error: $e')),
        );
      }
    }
  }

  Future<void> _handlePhoneVerificationSuccess() async {
    if (!mounted || _pendingPhoneNumber == null) return;

    try {
      final userRef =
          FirebaseFirestore.instance.collection('users').doc(widget.userId);
      await userRef.update({
        'phoneNumber': _pendingPhoneNumber,
        'phoneVerified': true,
        'updatedAt': FieldValue.serverTimestamp(),
      }).timeout(_ProfileScreenConfig.serverTimeoutMedium);

      if (mounted) {
        setState(() {
          _phoneController.text = _pendingPhoneNumber!;
          _originalPhoneNumber = _pendingPhoneNumber;
          _isPhoneVerificationVisible = false;
          _pendingPhoneNumber = null;
          _verificationId = null;
          _otpController.clear();
          _countdownTimer?.cancel();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Phone number verified successfully!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save phone number: $e')),
        );
      }
    }
  }

  Future<void> _showImageSourceDialog() async {
    return showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Change Profile Picture'),
          content: const Text('Choose an option:'),
          actions: <Widget>[
            TextButton.icon(
              icon: const Icon(Icons.camera_alt),
              label: const Text('Camera'),
              onPressed: () {
                Navigator.of(context).pop();
                _pickImage(ImageSource.camera);
              },
            ),
            TextButton.icon(
              icon: const Icon(Icons.photo_library),
              label: const Text('Gallery'),
              onPressed: () {
                Navigator.of(context).pop();
                _pickImage(ImageSource.gallery);
              },
            ),
            if (_profilePictureUrl != null)
              TextButton.icon(
                icon: const Icon(Icons.delete, color: Colors.red),
                label: const Text('Remove', style: TextStyle(color: Colors.red)),
                onPressed: () {
                  Navigator.of(context).pop();
                  _removeProfilePicture();
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        throw Exception('You must be logged in to upload images.');
      }

      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: _ProfileScreenConfig.imageMaxWidth,
        maxHeight: _ProfileScreenConfig.imageMaxHeight,
        imageQuality: _ProfileScreenConfig.imageQuality,
      );

      if (image == null || !mounted) return;
      setState(() => _isUploadingImage = true);

      final String fileName = 'profile_pictures/${currentUser.uid}.jpg';
      final Reference ref = FirebaseStorage.instance.ref().child(fileName);
      final metadata = SettableMetadata(contentType: 'image/jpeg');

      final uploadTask = ref.putFile(File(image.path), metadata);
      final TaskSnapshot snapshot =
          await uploadTask.timeout(_ProfileScreenConfig.imageUploadTimeout);
      final String downloadUrl = await snapshot.ref.getDownloadURL();

      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .update({
        'profilePictureUrl': downloadUrl,
        'updatedAt': FieldValue.serverTimestamp(),
      }).timeout(_ProfileScreenConfig.serverTimeoutLong);

      if (mounted) {
        setState(() => _profilePictureUrl = downloadUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile picture updated!')),
        );
      }
    } on TimeoutException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Upload timeout. Please try again.')),
        );
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: ${e.message}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('An unexpected error occurred: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _removeProfilePicture() async {
    if (_profilePictureUrl == null) return;
    setState(() => _isUploadingImage = true);

    try {
      // Delete from Firebase Storage
      final Reference ref =
          FirebaseStorage.instance.refFromURL(_profilePictureUrl!);
      await ref.delete().catchError((_) {
        // Ignore if file doesn't exist
      });

      // Remove from Firestore document
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .update({
        'profilePictureUrl': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        setState(() => _profilePictureUrl = null);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile picture removed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove profile picture: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _saveCredentials() async {
    if (!_formKey.currentState!.validate() || !_isDirty) {
      if (!_isDirty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No changes to save.')),
        );
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final updates = <String, dynamic>{
        'username': _usernameController.text.trim(),
        'fullName': _fullNameController.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .update(updates)
          .timeout(_ProfileScreenConfig.serverTimeoutMedium);

      if (mounted) {
        setState(() => _isDirty = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profile saved successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save profile: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          IconButton(
            onPressed: (_isLoading || !_isDirty) ? null : _saveCredentials,
            icon: Stack(
              alignment: Alignment.topRight,
              children: [
                const Icon(Icons.save),
                if (_isDirty)
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 8, minHeight: 8),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 50,
                          backgroundImage: _profilePictureUrl != null
                              ? NetworkImage(_profilePictureUrl!)
                              : const AssetImage('assets/images/profile.png')
                                  as ImageProvider,
                          child: _isUploadingImage
                              ? const CircularProgressIndicator(
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(Colors.white),
                                )
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: _showImageSourceDialog,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Theme.of(context).primaryColor,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                              child: const Icon(Icons.camera_alt, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildUsernameEditor(),
                    const SizedBox(height: 20),
                    _buildTextFormFieldCard(
                      controller: _fullNameController,
                      hintText: 'Full Name',
                      icon: Icons.person_outline,
                      validator: (value) => (value == null || value.isEmpty)
                          ? 'Please enter your full name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: const Icon(Icons.email_outlined),
                        title: TextFormField(
                          controller: _emailController,
                          readOnly: true,
                          decoration: const InputDecoration(
                            hintText: 'Email',
                            border: InputBorder.none,
                          ),
                        ),
                        subtitle: const Text("Email cannot be changed here."),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _buildPhoneFieldCard(),
                    if (_isPhoneVerificationVisible) ...[
                      const SizedBox(height: 12),
                      _buildOtpCard(),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildUsernameEditor() {
    return _isEditingUsername
        ? SizedBox(
            width: 200,
            child: TextFormField(
              controller: _usernameController,
              decoration: const InputDecoration(
                hintText: 'Enter username',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              onEditingComplete: () => setState(() => _isEditingUsername = false),
              autofocus: true,
            ),
          )
        : GestureDetector(
            onTap: () => setState(() => _isEditingUsername = true),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _usernameController.text.isNotEmpty
                      ? _usernameController.text
                      : 'Tap to set username',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: _usernameController.text.isEmpty ? Colors.grey : null,
                      ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.edit, size: 20, color: Colors.grey[600]),
              ],
            ),
          );
  }

  Widget _buildTextFormFieldCard({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Icon(icon),
        title: TextFormField(
          controller: controller,
          decoration: InputDecoration(hintText: hintText, border: InputBorder.none),
          validator: validator,
          keyboardType: keyboardType,
        ),
      ),
    );
  }

  Widget _buildPhoneFieldCard() {
    final bool isPhoneChanged = _originalPhoneNumber == null || _phoneController.text != _originalPhoneNumber;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: const Icon(Icons.phone_outlined),
        title: TextFormField(
          controller: _phoneController,
          decoration: const InputDecoration(
            hintText: 'Phone Number (e.g. +60123456789)',
            border: InputBorder.none,
          ),
          keyboardType: TextInputType.phone,
          onChanged: (value) {
            _markAsDirty();
            setState(() {
              if (value.length >= 10) {
                _pendingPhoneNumber = value;
              } else {
                _pendingPhoneNumber = null;
              }
            });
          },
        ),
        subtitle: Text(isPhoneChanged ? "Phone number needs verification" : "Phone number verified"),
        trailing: (_pendingPhoneNumber != null && isPhoneChanged)
            ? ElevatedButton(
                onPressed: _isVerifyingPhone ? null : () => _verifyPhoneNumber(_phoneController.text),
                child: _isVerifyingPhone
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Verify'),
              )
            : null,
      ),
    );
  }

  Widget _buildOtpCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text('Enter verification code', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            PinCodeTextField(
              appContext: context,
              length: 6,
              controller: _otpController,
              onCompleted: _verifyOTP,
              pinTheme: PinTheme(
                shape: PinCodeFieldShape.box,
                borderRadius: BorderRadius.circular(8),
                fieldHeight: 50,
                fieldWidth: 40,
                activeFillColor: Colors.white,
              ),
              keyboardType: TextInputType.number,
            ),
            if (_remainingTime > 0)
              Text('Resend code in $_remainingTime seconds'),
          ],
        ),
      ),
    );
  }
}