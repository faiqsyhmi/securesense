import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../model/crime_record.dart';
import 'api_config.dart';

class CrimeDataApi {
  static Future<List<CrimeRecord>> load() async {
    final url = ApiConfig.crimeData;
    if (url == null) throw Exception('API_URL is not set in .env');
    final response = await http.get(url).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw Exception('Server error ${response.statusCode}');
    }
    return parse(response.body);
  }

  /// Skips malformed rows so one bad record cannot hide the rest.
  @visibleForTesting
  static List<CrimeRecord> parse(String body) {
    final records = <CrimeRecord>[];
    for (final row in json.decode(body) as List<dynamic>) {
      try {
        records.add(CrimeRecord.fromJson(row as Map<String, dynamic>));
      } on Object catch (e) {
        debugPrint('Skipped crime record: $e');
      }
    }
    return records;
  }
}
