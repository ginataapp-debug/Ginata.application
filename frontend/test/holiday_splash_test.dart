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
    'startup child mounts immediately; guest must pull or skip, even after waiting',
    (tester) async {
      await tester.pumpWidget(app(DateTime.utc(2026, 11, 30, 21)));
      final initial = tester.element(find.text('Ready'));
      expect(find.text('Merry Christmas!'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(seconds: 15));
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Tug the gold star'), findsOneWidget);
      await tester.tap(find.text('Skip'));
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

  testWidgets('background swipes leave the greeting and child in place', (
    tester,
  ) async {
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
    await tester.pump(const Duration(seconds: 8));
    final logo = tester.getCenter(find.text('Ginata'));
    await tester.drag(find.text('Ginata'), const Offset(130, 90));
    await tester.pump(const Duration(seconds: 8));
    expect(tester.getCenter(find.text('Ginata')), logo);
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
  });

  testWidgets('lodge camera repeats in landscape until skipped', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(740, 320);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
    double zoom() => tester
        .widget<Transform>(
          find
              .ancestor(
                of: find.byType(Image),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform
        .storage[0];
    await tester.pump(const Duration(seconds: 7));
    final first = zoom();
    await tester.pump(const Duration(milliseconds: 3500));
    expect(zoom(), greaterThan(first + .3));
    await tester.pump(const Duration(milliseconds: 3500));
    expect(zoom(), closeTo(first, .001));
    expect(
      find.byKey(const ValueKey('holiday-grip')).hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Skip').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
  });

  testWidgets('tap stirs the glass without dismissing or lifting the base', (
    tester,
  ) async {
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
    await tester.pump(const Duration(seconds: 4));
    final globe = find.byKey(const ValueKey('holiday-globe'));
    final grip = find.byKey(const ValueKey('holiday-grip'));
    final before = tester.getCenter(globe);
    expect(
      (before.dx - tester.getCenter(grip).dx).abs(),
      lessThanOrEqualTo(6.1),
    );
    await tester.tap(globe);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getCenter(globe), before);
    final rotation = tester.widget<Transform>(
      find.descendant(of: globe, matching: find.byType(Transform)).first,
    );
    expect(rotation.transform.storage[1].abs(), greaterThan(.01));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
  });

  testWidgets('pull down opens the mounted screen on release', (tester) async {
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
    final initial = tester.element(find.text('Ready'));
    expect(find.text('Tug the gold star'), findsOneWidget);
    final cueY = tester.getCenter(find.text('Tug the gold star')).dy;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('holiday-grip'))),
    );
    await gesture.moveBy(const Offset(0, 34));
    await gesture.moveBy(const Offset(0, 138));
    await tester.pump();
    expect(find.text('Release to open'), findsOneWidget);
    expect(tester.getCenter(find.text('Release to open')).dy, cueY);
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 340));
    await tester.pump();
    expect(find.text('Skip'), findsNothing);
    expect(tester.element(find.text('Ready')), same(initial));
  });

  testWidgets(
    'a sideways pull stretches the ribbon and opens the same mounted screen',
    (tester) async {
      await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
      final initial = tester.element(find.text('Ready'));
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('holiday-grip'))),
      );
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(145, -20));
      await tester.pump();
      expect(find.text('Release to open'), findsOneWidget);
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 340));
      await tester.pump();
      expect(find.text('Skip'), findsNothing);
      expect(tester.element(find.text('Ready')), same(initial));
    },
  );

  testWidgets('short pull settles back and Skip remains usable', (
    tester,
  ) async {
    await tester.pumpWidget(app(DateTime.utc(2026, 12, 25)));
    await tester.dragFrom(
      tester.getCenter(find.byKey(const ValueKey('holiday-grip'))),
      const Offset(0, 36),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Tug the gold star'), findsOneWidget);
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
