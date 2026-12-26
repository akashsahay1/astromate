import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/config.dart';

/// Free kundli / panchang worked out on our server (admin/src/lib/vedic.ts). Times are IST; no place → New Delhi.
class VedicApi {
  static Future<Map<String, dynamic>> _get(String path, Map<String, String> q) async {
    final base = await Config.baseUrl;
    final r = await http.get(Uri.parse('$base/public/$path').replace(queryParameters: q)).timeout(const Duration(seconds: 15));
    final j = jsonDecode(r.body);
    if (j is! Map<String, dynamic> || j['success'] != true) {
      throw Exception(j is Map && j['error'] != null ? j['error'] : 'Could not work this out. Please try again.');
    }
    return j;
  }

  static Map<String, String> _at(({double lat, double lng})? at) => at == null ? {} : {'lat': '${at.lat}', 'lon': '${at.lng}'};

  /// [date] YYYY-MM-DD, [time] HH:mm (IST, noon if null).
  static Future<Map<String, dynamic>> kundli(String date, String? time, ({double lat, double lng})? at) async =>
      (await _get('kundli', {'date': date, 'time': ?time, ..._at(at)}))['kundli'] as Map<String, dynamic>;

  static Future<Map<String, dynamic>> panchang(String date, ({double lat, double lng})? at) async =>
      (await _get('panchang', {'date': date, ..._at(at)}))['panchang'] as Map<String, dynamic>;
}
