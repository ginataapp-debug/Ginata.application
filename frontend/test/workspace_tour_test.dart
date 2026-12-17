import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/settings_screen.dart';
import 'package:ginata_app/screens/workspace_tour.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Settings delegates the guide to the workspace when available', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const storage = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      storage,
      (_) async => null,
    );
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(home: SettingsScreen(onOpenGuide: () => opened = true)),
    );
    await tester.pumpAndSettle();
    final guide = find.text('Quick start guide');
    await tester.scrollUntilVisible(guide, 250);
    await tester.pumpAndSettle();
    await tester.tap(guide);
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.byTooltip('Close guide'), findsNothing);
  });

  testWidgets('small landscape, reduced motion, tip, topics and deep link', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 320);
    addTearDown(tester.view.reset);
    GuideTarget? opened;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(1.3),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showWorkspaceTour(
                context,
                staff: false,
                onOpen: (v) => opened = v,
              ),
              child: const Text('Guide'),
            ),
          ),
        ),
      ),
    );
    Future<void> press(String text) async {
      final button = find.text(text);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await press('Guide');
    await press('Tip');
    expect(find.text('Hide tip'), findsOneWidget);
    await press('Topics  1/9');
    await press('Protect your dates');
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(find.text('Protect your dates'), findsOneWidget);
    await press('Calendar');
    expect(opened, GuideTarget.calendar);
    await press('Guide');
    await press('Topics  1/9');
    await press('Work with your team');
    await press('Team tasks');
    expect(opened, GuideTarget.team);
    expect(tester.takeException(), isNull);
  });
  for (final staff in [false, true]) {
    testWidgets('${staff ? 'Staff desktop' : 'Host phone'} tour completes', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = staff
          ? const Size(1280, 800)
          : const Size(360, 640);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWorkspaceTour(context, staff: staff),
                child: const Text('Open guide'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open guide'));
      await tester.pumpAndSettle();
      expect(
        find.text(staff ? 'Find your assignments' : 'Make Ginata yours'),
        findsOneWidget,
      );
      for (var step = 1; step < (staff ? 4 : 9); step++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close guide'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
