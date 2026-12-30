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

  /// Throws [FormatException] without a valid date and count, rather than
  /// inventing values that would distort the statistics.
  factory CrimeRecord.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key]?.toString() ?? 'Unknown';
    return CrimeRecord(
      state: text('state'),
      district: text('district'),
      category: text('category'),
      type: text('type'),
      date: DateTime.parse(text('date')),
      count: num.parse(text('count')).toInt(),
    );
  }
}
