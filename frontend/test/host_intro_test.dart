import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/settings_screen.dart';
import 'package:ginata_app/screens/login_screen.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/theme/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('About explains guest payments and paid plans on a phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    const storage = MethodChannel(
      'plugins.it_nomads.com/flutter_secure_storage',
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      storage,
      (_) async => null,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildGinataTheme(GinataAppearance.classic, true),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Sign Out'), 300);
    await tester.pumpAndSettle();
    expect(find.text('What is Ginata?'), findsOneWidget);
    expect(find.textContaining('Guests pay you directly.'), findsOneWidget);
    expect(find.textContaining('paid plan.'), findsOneWidget);
    expect(find.text('Balance due · KES 7,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign in and sign up explain short stays and tracking deposits', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(onLoginSuccess: () {})),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Ginata helps short-stay hosts'),
      findsOneWidget,
    );
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Record deposits as guests pay you.'),
      findsOneWidget,
    );
  });
}
