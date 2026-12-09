import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';

class LocalStorageService {
  late SharedPreferences _prefs;
  static const _secureStorage = FlutterSecureStorage(aOptions: AndroidOptions());

  static const String _authTokenKey = 'auth_token';
  static const String _userIdKey = 'user_id';
  static const String _userTypeKey = 'user_type'; // no longer written; still cleared on logout for old installs
  static const String _isLoggedInKey = 'is_logged_in'; // same
  static const String _userDataKey = 'user_data';
  static const String _astrologerOptionsKey = 'astrologer_options';
  static const String _astrologerOptionsCacheTimeKey = 'astrologer_options_cache_time';

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // Auth token (secure storage)
  Future<void> saveAuthToken(String token) => _secureStorage.write(key: _authTokenKey, value: token);

  Future<String?> getAuthToken() => _secureStorage.read(key: _authTokenKey);

  Future<void> saveUserId(String userId) => _prefs.setString(_userIdKey, userId);

  // Failed billing retry queue (kept apart from user_data so it can't overwrite the profile)
  Future<void> saveBillingQueue(String queueJson) => _prefs.setString('billing_retry_queue', queueJson);

  String? getBillingQueue() => _prefs.getString('billing_retry_queue');

  /// The signed-in user's cached profile.
  Map<String, dynamic>? getUserMap() {
    final s = _prefs.getString(_userDataKey);
    if (s == null) return null;
    try {
      return json.decode(s) as Map<String, dynamic>;
    } catch (e) {
      return null;
    }
  }

  Future<void> saveUserMap(Map<String, dynamic> userMap) => _prefs.setString(_userDataKey, json.encode(userMap));

  /// Logout: token, user id and profile, cached options.
  Future<void> clearUserData() async {
    await _secureStorage.delete(key: _authTokenKey);
    for (final k in [_userIdKey, _userTypeKey, _isLoggedInKey, _userDataKey, _astrologerOptionsKey, _astrologerOptionsCacheTimeKey]) {
      await _prefs.remove(k);
    }
  }

  Future<void> saveString(String key, String value) => _prefs.setString(key, value);

  String? getString(String key) => _prefs.getString(key);

  // Astrologer options cache (24h)
  Future<void> saveAstrologerOptions(Map<String, List<String>> options) async {
    await _prefs.setString(_astrologerOptionsKey, json.encode(options));
    await _prefs.setInt(_astrologerOptionsCacheTimeKey, DateTime.now().millisecondsSinceEpoch);
  }

  Map<String, List<String>>? getCachedAstrologerOptions({Duration maxAge = const Duration(hours: 24)}) {
    final at = _prefs.getInt(_astrologerOptionsCacheTimeKey);
    final s = _prefs.getString(_astrologerOptionsKey);
    if (at == null || s == null || DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at)) > maxAge) return null;
    try {
      final m = json.decode(s) as Map<String, dynamic>;
      return {'languages': List<String>.from(m['languages'] ?? []), 'skills': List<String>.from(m['skills'] ?? [])};
    } catch (_) {
      return null; // old '|'-joined format or bad data: fetch again
    }
  }
}
