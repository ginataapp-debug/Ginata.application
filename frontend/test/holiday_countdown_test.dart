import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/widgets/holiday_countdown.dart';

void main() {
  testWidgets('flaps turn on rollover with a single accessible countdown', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 31, 20, 59);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HolidayCountdown(now: () => now)),
      ),
    );
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.bySemanticsLabel(
        '0 days, 0 hours, 0 minutes and 59 seconds until 2027 in Kenya',
      ),
      findsOneWidget,
    );
    expect(find.text('01'), findsWidgets);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('01'), findsNothing);
    expect(find.text('59'), findsOneWidget);
  });
  testWidgets('Santa reveals a wish, expiry refreshes on resume', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 27);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [HolidayCountdown(now: () => now)]),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Open Santa’s surprise'));
    await tester.pump();
    expect(find.textContaining('A wish from Santa'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close Santa’s wish'));
    await tester.pump();
    expect(find.textContaining('A wish from Santa'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    now = DateTime.utc(2027, 1, 7, 21);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Merry Christmas!'), findsNothing);
    expect(find.text('Happy New Year, 2027!'), findsNothing);
  });

  testWidgets('holiday shows the chosen flip clock without style controls', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 31, 20, 59, 30);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HolidayCountdown(now: () => now)),
      ),
    );
    const timer =
        '0 days, 0 hours, 0 minutes and 30 seconds until 2027 in Kenya';
    expect(find.bySemanticsLabel(timer), findsOneWidget);
    expect(find.text('30'), findsOneWidget);
    for (final label in ['Ornaments', 'Ribbon', 'Flip']) {
      expect(find.text(label), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('countdown opens and closes at midnight in Kenya', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 11, 30, 20, 59, 59);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [HolidayCountdown(now: () => now)]),
        ),
      ),
    );
    expect(find.text('Merry Christmas!'), findsNothing);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('31'), findsOneWidget);
    now = DateTime.utc(2026, 12, 31, 20, 59, 59);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('01'), findsOneWidget);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Happy New Year, 2027!'), findsOneWidget);
    expect(find.text('Sec'), findsNothing);
    now = now.add(const Duration(days: 7));
    await tester.pump(const Duration(days: 7));
    expect(find.text('Happy New Year, 2027!'), findsNothing);
  });

  testWidgets('compact phone with large text and reduced motion', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            disableAnimations: true,
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                HolidayCountdown(now: () => DateTime.utc(2026, 12, 27)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('04'), findsOneWidget);
    expect(find.text('21'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
