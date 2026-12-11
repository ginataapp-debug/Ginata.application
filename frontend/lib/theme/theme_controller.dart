import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum GinataAppearance {
  classic('classic', 'Current Ginata'),
  sage('sage', 'Sage Glass'),
  boutique('boutique', 'Boutique Stays');

  const GinataAppearance(this.preference, this.label);

  final String preference;
  final String label;
}

class ThemeController extends ChangeNotifier {
  ThemeController._();

  static final ThemeController instance = ThemeController._();
  // The marketing site uses the same preference on the Flutter web origin.
  static const preferenceKey = 'ginata_appearance';

  GinataAppearance _appearance = GinataAppearance.classic;

  GinataAppearance get appearance => _appearance;
  ThemeMode get mode => ThemeMode.light;

  Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(preferenceKey);
      _appearance = GinataAppearance.values.firstWhere(
        (appearance) => appearance.preference == saved,
        orElse: () => GinataAppearance.classic,
      );
    } on Exception {
      _appearance = GinataAppearance.classic;
    }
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
