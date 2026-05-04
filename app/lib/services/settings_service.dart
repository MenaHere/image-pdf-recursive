import 'package:shared_preferences/shared_preferences.dart';

/// Persistent user settings.
class SettingsService {
  static const _keyMaxConcurrent = 'maxConcurrentThumbnails';
  static const _defaultMaxConcurrent = 4;

  static Future<int> getMaxConcurrent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyMaxConcurrent) ?? _defaultMaxConcurrent;
  }

  static Future<void> setMaxConcurrent(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMaxConcurrent, value);
  }
}
