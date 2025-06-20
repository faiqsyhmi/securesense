import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../model/crime_record.dart';

class ApiLoader {
  static Future<List<CrimeRecord>> loadCrimeData() async {
    final client = http.Client();
    try {
      final apiUrl = dotenv.env['API_URL'] ?? '';
      if (apiUrl.isEmpty) {
        throw Exception('API_URL not set in .env');
      }
      final response = await client
          .get(Uri.parse(apiUrl))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> jsonData = json.decode(response.body);
        return jsonData.map((json) => CrimeRecord.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load crime data: ${response.statusCode}');
      }
    } catch (e) {
      print('Error loading from API: $e');
      throw Exception('Network error: ${e.toString()}');
    } finally {
      client.close();
    }
  }
}