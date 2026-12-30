import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/friend_service.dart';

/// Pending friend requests with Accept and Decline. Empty when there are none.
class FriendRequestList extends StatefulWidget {
  const FriendRequestList({super.key, required this.service, this.firestore});

  final FriendService service;
  final FirebaseFirestore? firestore;

  @override
  State<FriendRequestList> createState() => _FriendRequestListState();
}

class _FriendRequestListState extends State<FriendRequestList> {
  late final _requests = FriendService.requests(widget.service.userId,
      firestore: widget.firestore);
  final _busy = <String>{};

  Future<void> _answer(FriendRequest request, {required bool accept}) async {
    setState(() => _busy.add(request.senderId));
    String message;
    try {
      if (accept) {
        await widget.service.accept(request.senderId);
        message = 'You are now friends';
      } else {
        await widget.service.decline(request.senderId);
        message = 'Request declined';
      }
    } catch (e) {
      debugPrint('Friend request not answered: $e');
      message = 'Something went wrong. Please try again.';
    }
    if (!mounted) return;
    setState(() => _busy.remove(request.senderId));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FriendRequest>>(
      stream: _requests,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Could not load friend requests.'),
          );
        }
        final requests = snapshot.data ?? const [];
        if (requests.isEmpty) return const SizedBox.shrink();
        return ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(8),
            children: [for (final request in requests) _card(request)],
          ),
        );
      },
    );
  }

  Widget _card(FriendRequest request) {
    final busy = _busy.contains(request.senderId);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${request.name.isEmpty ? 'Someone' : request.name} wants to be your friend',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (request.contact.isNotEmpty) Text(request.contact),
            const SizedBox(height: 4),
            const Text(
              'Friends get your SOS alerts, including your location. '
              'Accept only people you know.',
              style: TextStyle(fontSize: 12),
            ),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed:
                      busy ? null : () => _answer(request, accept: false),
                  child: const Text('Decline'),
                ),
                FilledButton(
                  onPressed: busy ? null : () => _answer(request, accept: true),
                  child: const Text('Accept'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
