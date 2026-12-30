import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

/// Shown after a suspected fall. Sounds an alarm and sends an SOS unless the
/// user cancels before the countdown runs out.
class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({
    super.key,
    required this.onSendSos,
    this.countdown = const Duration(seconds: 30),
    this.playAlarm = true,
  });

  final VoidCallback onSendSos;
  final Duration countdown;
  final bool playAlarm;

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  AudioPlayer? _player;
  late final Timer _timer;
  late int _secondsLeft = widget.countdown.inSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) _sendSos();
    });
    if (widget.playAlarm) _playAlarm();
  }

  Future<void> _playAlarm() async {
    try {
      final player = _player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('sounds/alarm.mp3'));
    } catch (e) {
      debugPrint('Error playing alarm: $e');
    }
  }

  void _sendSos() {
    _timer.cancel();
    widget.onSendSos();
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _timer.cancel();
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // An accidental back gesture must not cancel the SOS.
      child: Scaffold(
        backgroundColor: Colors.red.shade800,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.warning, size: 100, color: Colors.white),
                  const SizedBox(height: 20),
                  const Text(
                    'FALL DETECTED',
                    style: TextStyle(fontSize: 30, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Sending an SOS to your contacts in $_secondsLeft s',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 18, color: Colors.white),
                  ),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.red.shade800,
                        padding: const EdgeInsets.symmetric(vertical: 24),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text("I'M SAFE",
                          style: TextStyle(fontSize: 24)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextButton(
                    onPressed: _sendSos,
                    child: const Text(
                      'Send SOS now',
                      style: TextStyle(fontSize: 18, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
