import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/widgets/ginata_nav_shell.dart';

void main() {
  testWidgets('five reachable destinations respect narrow phones and gesture insets', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [320.0, 374.0, 390.0, 430.0, 560.0]) {
      tester.view.physicalSize = Size(width, 734);
      String? selected;
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 734), padding: const EdgeInsets.only(bottom: 24)),
          child: GinataNavShell(
            screens: const {}, onRouteChange: (s) => selected = s,
            onMoreSelected: () => selected = 'more', child: const SizedBox(),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      final nav = tester.getRect(find.byType(NavigationBar));
      expect(nav.width, lessThanOrEqualTo(450));
      expect(nav.bottom, lessThanOrEqualTo(710));
      for (final (index, route) in ['/', '/properties', '/calendar', '/reservations', 'more'].indexed) {
        await tester.tapAt(Offset(nav.left + (index + .5) * nav.width / 5, nav.center.dy));
        await tester.pumpAndSettle();
        expect(selected, route);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('GinataNavShell renders Sidebar on desktop (>= 600px)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var settingsOpened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: GinataNavShell(
          screens: const {'/': SizedBox()},
          onSettingsSelected: () => settingsOpened = true,
          child: const Text('Content'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavSidebar), findsOneWidget);
    expect(find.byType(NavMobileBar), findsNothing);
    final settings = find.text('Settings');
    await tester.tap(settings);
    expect(settingsOpened, isTrue);
    expect(find.text('Admin Console'), findsNothing);
  });

  testWidgets('desktop shows the admin shortcut only when supplied', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: GinataNavShell(
          screens: const {'/': SizedBox()},
          onAdminSelected: () => selected = true,
          child: const Text('Content'),
        ),
      ),
    );
    await tester.tap(find.text('Admin Console'));
    expect(selected, isTrue);
  });

  testWidgets('GinataNavShell renders MobileBar on mobile (< 600px)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: GinataNavShell(
          screens: {'/': SizedBox()},
          child: Text('Content'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavMobileBar), findsOneWidget);
    expect(find.byType(NavSidebar), findsNothing);
  });

  testWidgets(
    'More opens from mobile navigation and selects secondary routes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var moreOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: GinataNavShell(
            currentRoute: '/finances',
            screens: const {'/': SizedBox()},
            onMoreSelected: () => moreOpened = true,
            child: const Text('Content'),
          ),
        ),
      );

      final navigation = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(navigation.selectedIndex, 4);
      await tester.tap(find.text('More'));
      expect(moreOpened, isTrue);
    },
  );
}
