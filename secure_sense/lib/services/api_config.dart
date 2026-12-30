import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Backend addresses from `.env` (see `.env.example`).
class ApiConfig {
  static const _crimeDataPath = '/api/get_crime_data.php';

  static Uri? get crimeData =>
      _parse(_value('API_URL')) ?? _join(_crimeDataPath);

  static Uri? get feedback => _join('/api/submit_feedback.php');

  /// API_BASE_URL, or derived from API_URL for older `.env` files.
  static String get _baseUrl {
    final base = _value('API_BASE_URL');
    if (base.isNotEmpty) return base.replaceFirst(RegExp(r'/+$'), '');
    final apiUrl = _value('API_URL');
    return apiUrl.endsWith(_crimeDataPath)
        ? apiUrl.substring(0, apiUrl.length - _crimeDataPath.length)
        : '';
  }

  static Uri? _join(String path) =>
      _baseUrl.isEmpty ? null : _parse('$_baseUrl$path');

  static String _value(String key) => dotenv.env[key]?.trim() ?? '';

  static Uri? _parse(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.hasAuthority ? uri : null;
  }
}
