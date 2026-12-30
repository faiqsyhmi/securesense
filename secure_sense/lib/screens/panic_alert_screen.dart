import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';

import '../services/sos_service.dart';
import '../utils/app_constants.dart';

class PanicAlertScreen extends StatefulWidget {
  const PanicAlertScreen({required this.userId, super.key, this.service});

  final String userId;
  final SosService? service;

  @override
  State<PanicAlertScreen> createState() => _PanicAlertScreenState();
}

class _PanicAlertScreenState extends State<PanicAlertScreen> {
  late final SosService _sos = widget.service ?? SosService.instance;

  Future<void> _toggleSos() async {
    if (_sos.isActive) {
      if (await _confirmCancel()) await _sos.cancel();
      return;
    }
    // Start first: nothing may delay the alert.
    final sending = _sos.trigger(widget.userId);
    Vibration.vibrate(duration: 1000)
        .catchError((Object e) => debugPrint('Vibration unavailable: $e'));
    await sending;
  }

  Future<bool> _confirmCancel() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel SOS?'),
          content: const Text('Your contacts will be told that you are safe.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep SOS active'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel SOS'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _callEmergency() async {
    try {
      await launchUrl(Uri(scheme: 'tel', path: AppConstants.emergencyNumber));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not open the dialler. '
              'Call ${AppConstants.emergencyNumber} yourself.')));
    }
  }

  static (IconData, Color, String) _describe(DeliveryStatus status) =>
      switch (status) {
        DeliveryStatus.sending => (Icons.schedule, Colors.orange, 'Sending...'),
        DeliveryStatus.sent => (Icons.check_circle, Colors.green, 'Alert sent'),
        DeliveryStatus.queued => (
            Icons.cloud_off,
            Colors.orange,
            'No connection. Will send when back online'
          ),
        DeliveryStatus.failed => (Icons.error, Colors.red, 'Not delivered'),
      };

  Widget _buildContacts() {
    if (_sos.isLoadingContacts) {
      return const Center(child: CircularProgressIndicator());
    }
    final contacts = _sos.contacts;
    if (contacts.isEmpty) {
      return Card(
        color: Colors.red.shade900,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Nobody was alerted: no emergency contacts could be found. '
            'Call ${AppConstants.emergencyNumber} if you need help.',
            style: TextStyle(fontSize: 16, color: Colors.white),
          ),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          for (final contact in contacts)
            () {
              final (icon, color, label) = _describe(contact.status);
              return ListTile(
                leading: Icon(icon, color: color),
                title: Text(contact.name),
                subtitle: Text(label),
              );
            }(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _sos, builder: (context, _) => _buildScreen());

  Widget _buildScreen() {
    final active = _sos.isActive;
    return Scaffold(
      appBar: AppBar(title: const Text('Panic Alert')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 100),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Colors.blue[200]),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'The panic alert sends your location to friends who '
                      'receive your alerts. It does not contact the police.',
                      style: TextStyle(color: Colors.blue[100], fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Semantics(
              button: true,
              label: active ? 'Cancel SOS' : 'Send SOS',
              child: GestureDetector(
                onTap: _toggleSos,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeInOut,
                  width: active ? 250 : 200,
                  height: active ? 250 : 200,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active
                        ? Colors.redAccent
                        : const Color.fromARGB(255, 255, 89, 43),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        spreadRadius: 4,
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    active ? 'SOS ACTIVE\nTap to cancel' : 'HELP !!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(active ? Icons.warning : Icons.check_circle,
                    color: active ? Colors.red : Colors.green),
                const SizedBox(width: 10),
                Text(
                  active ? 'Emergency Alert Active' : 'Ready',
                  style: TextStyle(
                      fontSize: 18, color: active ? Colors.red : Colors.green),
                ),
              ],
            ),
            if (active) ...[const SizedBox(height: 24), _buildContacts()],
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: _callEmergency,
              icon: const Icon(Icons.call),
              label: const Text('Call ${AppConstants.emergencyNumber}'),
            ),
          ],
        ),
      ),
    );
  }
}
