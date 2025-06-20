import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

@immutable
class CrimeRecord {
  final String state;
  final String district;
  final String category;
  final String type;
  final DateTime date;
  final int count;

  const CrimeRecord({
    required this.state,
    required this.district,
    required this.category,
    required this.type,
    required this.date,
    required this.count,
  });

  factory CrimeRecord.fromJson(Map<String, dynamic> json) {
    try {
      return CrimeRecord(
        state: json['state']?.toString() ?? 'Unknown',
        district: json['district']?.toString() ?? 'Unknown',
        category: json['category']?.toString() ?? 'Unknown',
        type: json['type']?.toString() ?? 'Unknown',
        date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime.now(),
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      throw FormatException('Invalid crime record data: $e\nRaw data: $json');
    }
  }

  @override
  String toString() {
    return 'CrimeRecord{state: $state, district: $district, type: $type, '
        'date: ${DateFormat('yyyy-MM-dd').format(date)}, count: $count}';
  }
}
