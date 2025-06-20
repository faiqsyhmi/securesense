import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

class UrlIpCache {
  static Future<String> getUrlWithCachedIp(String url, String cacheKey) async {
    final prefs = await SharedPreferences.getInstance();
    String? cachedIp = prefs.getString(cacheKey);

    final uri = Uri.parse(url);
    String urlToUse;

    if (cachedIp != null) {
      urlToUse = uri.replace(host: cachedIp).toString();
    } else {
      final addresses = await InternetAddress.lookup(uri.host);
      if (addresses.isEmpty) throw Exception('Could not resolve host');
      final ip = addresses.first.address;
      await prefs.setString(cacheKey, ip);
      urlToUse = uri.replace(host: ip).toString();
    }
    return urlToUse;
  }

  static Map<String, String> hostHeader(String url, String urlWithIp) {
    final originalHost = Uri.parse(url).host;
    final ipHost = Uri.parse(urlWithIp).host;
    if (originalHost != ipHost) {
      return {'Host': originalHost};
    }
    return {};
  }
}