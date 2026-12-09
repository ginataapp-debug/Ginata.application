import 'package:flutter/material.dart';

/// Light-only theme controller for Ginata Property Management.
///
/// Dark mode has been removed. This controller is kept for API compatibility
/// but always returns ThemeMode.light as the only valid option.
class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();

  ThemeMode _mode = ThemeMode.light;
  bool _loaded = false;

  ThemeMode get mode => ThemeMode.light;
  bool get isLoaded => _loaded;

  static ThemeMode parse(String? value) {
    switch ((value ?? '').trim().toLowerCase()) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.light; // Dark mode removed, default to light
      default:
        return ThemeMode.light;
    }
  }

  static String valueOf(ThemeMode mode) {
    return 'light'; // Always return 'light' since dark mode is removed
  }

  static String labelOf(ThemeMode mode) {
    return 'Light'; // Always return 'Light' since dark mode is removed
  }

  Future<void> load() async {
    // Always use light mode in production - dark mode has been removed
    _mode = ThemeMode.light;
    _loaded = true;
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    // In light-only mode, we ignore the mode parameter and always use light
    if (_mode == ThemeMode.light) return;
    _mode = ThemeMode.light;
    notifyListeners();
  }

  /// Apply a preference supplied by the signed-in host profile.
  /// Since dark mode is removed, always use light.
  Future<void> applyServerPreference(String? value) async {
    _mode = ThemeMode.light;
    _loaded = true;
    notifyListeners();
  }
}
