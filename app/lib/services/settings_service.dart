import 'package:shared_preferences/shared_preferences.dart';

/// Persistent user settings.
class SettingsService {
  static const _keyMaxConcurrent = 'maxConcurrentThumbnails';
  static const _keyViewportPadding = 'viewportPadding';
  static const defaultMaxConcurrent = 4;
  static const defaultViewportPadding = 5;

  static Future<int> getMaxConcurrent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyMaxConcurrent) ?? defaultMaxConcurrent;
  }

  static Future<void> setMaxConcurrent(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyMaxConcurrent, value);
  }

  static Future<int> getViewportPadding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyViewportPadding) ?? defaultViewportPadding;
  }

  static Future<void> setViewportPadding(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyViewportPadding, value);
  }
}
