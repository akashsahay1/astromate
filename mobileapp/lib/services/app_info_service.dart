import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';

class AppInfoService {
  static PackageInfo? _packageInfo;

  static Future<void> initialize() async {
    try {
      _packageInfo = await PackageInfo.fromPlatform();
    } catch (e) {
      debugPrint('Failed to initialize app info: $e');
    }
  }

  /// Version + build, e.g. 1.2.0+14 (sent with error reports)
  static String get fullVersion => '${_packageInfo?.version ?? '1.0.0'}+${_packageInfo?.buildNumber ?? '1'}';
}
