import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'appearance_storage.dart'
    if (dart.library.js_interop) 'appearance_storage_web.dart';

enum GinataAppearance {
  classic('classic', 'Current Ginata'),
  sage('sage', 'Sage Glass'),
  boutique('boutique', 'Boutique Stays'),
  lagoon('lagoon', 'Lagoon House'),
  eclipse('eclipse', 'Eclipse Noir');

  const GinataAppearance(this.preference, this.label);

  final String preference;
  final String label;
}

class ThemeController extends ChangeNotifier {
  ThemeController._() {
    watchAppearanceStorage(preferenceKey, _applyPreference);
  }

  static final ThemeController instance = ThemeController._();
  // The marketing site uses the same preference on the Flutter web origin.
  static const preferenceKey = 'ginata_appearance';

  GinataAppearance _appearance = GinataAppearance.classic;

  GinataAppearance get appearance => _appearance;
  ThemeMode get mode => _appearance == GinataAppearance.eclipse
      ? ThemeMode.dark
      : ThemeMode.light;

  Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.reload();
      _applyPreference(preferences.getString(preferenceKey));
    } on Exception {
      // The current theme remains usable if local storage is unavailable.
    }
  }

  void _applyPreference(Object? saved) {
    final appearance = GinataAppearance.values.firstWhere(
      (option) => option.preference == saved,
      orElse: () => GinataAppearance.classic,
    );
    if (_appearance == appearance) return;
    _appearance = appearance;
    notifyListeners();
  }

  Future<void> setAppearance(GinataAppearance appearance) async {
    if (_appearance == appearance) return;
    _appearance = appearance;
    notifyListeners();
    final preferences = await SharedPreferences.getInstance();
    if (!await preferences.setString(preferenceKey, appearance.preference)) {
      throw StateError('Appearance could not be saved.');
    }
  }
}
