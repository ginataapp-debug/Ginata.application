import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/widgets/holiday_splash.dart';

void main() {
  Widget app(DateTime now, {bool reduced = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: HolidaySplash(
        now: () => now,
        child: const Scaffold(body: Text('Ready')),
      ),
    ),
  );

  testWidgets(
    'startup child mounts immediately, persists after automatic exit',
    (tester) async {
      await tester.pumpWidget(app(DateTime.utc(2026, 11, 30, 21)));
      final initial = tester.element(find.text('Ready'));
      expect(find.text('Merry Christmas!'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();
      expect(find.text('Skip'), findsNothing);
      expect(tester.element(find.text('Ready')), same(initial));
    },
  );

  testWidgets('January greeting can be skipped', (tester) async {
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 31, 21)));
    expect(find.text('Happy New Year, 2027!'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('Skip'), findsNothing);
  });

  for (final (date, reduced) in [
    (DateTime.utc(2026, 11, 30, 20), false),
    (DateTime.utc(2027, 1, 7, 21), false),
    (DateTime.utc(2026, 12, 26), true),
  ]) {
    testWidgets('no overlay at $date reduced=$reduced', (tester) async {
      await tester.pumpWidget(app(date, reduced: reduced));
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Skip'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
