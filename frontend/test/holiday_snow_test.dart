import 'package:ginata_app/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/widgets/holiday_snow.dart';

void main() {
  testWidgets(
    'snow preserves taps and ignores scroll gestures and reduced motion',
    (tester) async {
      int count = 0;
      Future<void> show(bool reduced) => tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(GinataAppearance.classic, true),
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: Scaffold(
              body: HolidaySnow(
                child: TextButton(
                  onPressed: () => count++,
                  child: const Text('Book'),
                ),
              ),
            ),
          ),
        ),
      );
      await show(false);
      final frost = find
          .descendant(
            of: find.byType(HolidaySnow),
            matching: find.byType(CustomPaint),
          )
          .first;
      final painter = tester.widget<CustomPaint>(frost).foregroundPainter!;
      int paints = 0;
      painter.addListener(() => paints++);
      await tester.drag(find.text('Book'), const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 200));
      expect(paints, 0);
      await tester.tap(find.text('Book'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(count, 1);
      expect(paints, greaterThan(0));
      await tester.pumpAndSettle();
      await show(true);
      await tester.pumpAndSettle();
      final before = paints;
      await tester.tap(find.text('Book'));
      await tester.pumpAndSettle();
      expect(count, 2);
      expect(paints, before);
    },
  );
}
