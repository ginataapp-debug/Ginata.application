import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/theme/holiday_window.dart';
import 'package:ginata_app/theme/theme_controller.dart';
import 'package:ginata_app/theme/ginata_theme.dart';

void main() {
  testWidgets(
    'seasonal branding expires in Kenya while retaining the workspace',
    (tester) async {
      var now = HolidayWindow.opening.subtract(const Duration(seconds: 1));
      final key = GlobalKey();
      await tester.pumpWidget(
        HolidayWindow(
          now: () => now,
          builder: (festive) => MaterialApp(
            theme: buildGinataTheme(GinataAppearance.classic, festive),
            home: Scaffold(key: key),
          ),
        ),
      );
      final original = key.currentState;
      expect(GinataFinish.of(key.currentContext!).festive, isFalse);
      now = HolidayWindow.opening;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(GinataFinish.of(key.currentContext!).festive, isTrue);
      now = HolidayWindow.closing;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(GinataFinish.of(key.currentContext!).festive, isFalse);
      expect(key.currentState, same(original));
    },
  );
}
