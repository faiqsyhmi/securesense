import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AlertHistoryScreen extends StatefulWidget {
  final String userId;

  const AlertHistoryScreen({required this.userId, super.key});

  @override
  State<AlertHistoryScreen> createState() => _AlertHistoryScreenState();
}

class _AlertHistoryScreenState extends State<AlertHistoryScreen> {
  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final hours = twoDigits(duration.inHours);
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    return '$hours:$minutes';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.userId.isEmpty) {
      return const Center(
        child: Text('Invalid user ID. Please log in again.'),
      );
    }

return Scaffold(
  appBar: AppBar(
    title: const Text('Alert History'),
  ),
  body: Column(
    children: [
      // Info message styled like other screens
      Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.blue.shade50.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: Colors.blue[200]),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'This page shows your recent SOS alerts, including start and end times. Ongoing alerts will auto-end after 24 hours.',
                style: TextStyle(
                  color: Colors.blue[100],
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<QuerySnapshot>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(widget.userId)
              .collection('sosHistory')
              .orderBy('alertStart', descending: true)
              .limit(20)
              .get(const GetOptions(source: Source.cache)),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              // If cache fails, try server
              return FutureBuilder<QuerySnapshot>(
                future: FirebaseFirestore.instance
                    .collection('users')
                    .doc(widget.userId)
                    .collection('sosHistory')
                    .orderBy('alertStart', descending: true)
                    .limit(20)
                    .get()
                    .timeout(const Duration(seconds: 8)),
                builder: (context, serverSnapshot) {
                  if (serverSnapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (serverSnapshot.hasError) {
                    return Center(child: Text('Error: ${serverSnapshot.error}'));
                  }
                  if (!serverSnapshot.hasData || serverSnapshot.data!.docs.isEmpty) {
                    return const Center(child: Text('No alert history available.'));
                  }
                  return _buildAlertsList(serverSnapshot.data!.docs);
                },
              );
            }
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const Center(child: Text('No alert history available.'));
            }

            return _buildAlertsList(snapshot.data!.docs);
          },
        ),
      ),
    ],
  ),
);
  }

  Widget _buildAlertsList(List<QueryDocumentSnapshot> alerts) {
    return RefreshIndicator(
      onRefresh: () async {
        try {
          await FirebaseFirestore.instance
              .collection('users')
              .doc(widget.userId)
              .collection('sosHistory')
              .orderBy('alertStart', descending: true)
              .limit(20)
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 8));
          
          if (mounted) {
            setState(() {});
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Refresh failed: $e')),
            );
          }
        }
      },
      child: ListView.builder(
        cacheExtent: 100,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: alerts.length,
        itemBuilder: (context, index) {
          return _buildAlertItem(alerts[index]);
        },
      ),
    );
  }

  Widget _buildAlertItem(QueryDocumentSnapshot alertDoc) {
    final alert = alertDoc.data() as Map<String, dynamic>;
    final alertStart = (alert['alertStart'] as Timestamp?)?.toDate();
    final alertEnd = (alert['alertEnd'] as Timestamp?)?.toDate();

    final now = DateTime.now();
    final autoEndTime = alertStart?.add(const Duration(hours: 24));
    
    String statusText;
    Color statusColor;
    bool isOngoing = false;

    if (alertEnd != null) {
      statusText = 'Ended: ${_formatDateTime(alertEnd)}';
      statusColor = Colors.grey;
    } else if (autoEndTime != null && now.isAfter(autoEndTime)) {
      statusText = 'Ended: Automatically after 24h';
      statusColor = Colors.grey;
    } else if (autoEndTime != null) {
      final remaining = autoEndTime.difference(now);
      statusText = 'Ongoing - ${_formatDuration(remaining)} remaining';
      statusColor = Colors.orange;
      isOngoing = true;
    } else {
      statusText = 'Ended: N/A';
      statusColor = Colors.red;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      child: ListTile(
        leading: Icon(
          Icons.warning,
          color: statusColor,
          size: 32,
        ),
        title: const Text(
          'SOS Alert',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            Text(
              'Started: ${alertStart != null ? _formatDateTime(alertStart) : 'N/A'}',
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 2),
            Text(
              statusText,
              style: TextStyle(
                fontSize: 14,
                color: statusColor,
                fontWeight: isOngoing ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            if (isOngoing && autoEndTime != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Auto-end: ${_formatDateTime(autoEndTime)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
          ],
        ),
        trailing: isOngoing
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange),
                ),
                child: const Text(
                  'ACTIVE',
                  style: TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return dateTime.toLocal().toString().split('.')[0];
  }
}
