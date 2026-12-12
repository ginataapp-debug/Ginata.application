import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/main.dart';
import 'package:ginata_app/screens/reservations_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/widgets/ginata_nav_shell.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'workspace loads tabs on demand and refreshes only the active tab',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const storage = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      messenger.setMockMethodCallHandler(storage, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(storage, null));

      final oldClient = ApiService.client;
      final oldToken = ApiService.authToken;
      ApiService.authToken = null;
      final paths = <String>[];
      ApiService.client = MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(switch (request.url.path) {
          '/api/v1/reservations' || '/api/v1/properties' => '[]',
          _ => '{}',
        }, 200);
      });
      addTearDown(() {
        ApiService.client = oldClient;
        ApiService.authToken = oldToken;
      });

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const MaterialApp(home: MainNavigationShell()));
      await tester.pumpAndSettle();
      expect(
        find.byType(ReservationsScreen, skipOffstage: false),
        findsNothing,
      );
      expect(
        paths,
        unorderedEquals([
          '/api/v1/reservations',
          '/api/v1/properties',
          '/api/v1/finances/summary',
          '/api/v1/subscription',
        ]),
      );

      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);

      await tester.tap(find.text('Stays'));
      await tester.pumpAndSettle();
      expect(find.byType(ReservationsScreen), findsOneWidget);
      expect(
        paths.where((path) => path == '/api/v1/reservations'),
        hasLength(2),
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 2));
      expect(
        paths.where((path) => path == '/api/v1/reservations'),
        hasLength(2),
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        paths.where((path) => path == '/api/v1/reservations'),
        hasLength(3),
      );

      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(
        paths.where((path) => path == '/api/v1/reservations'),
        hasLength(4),
      );
      expect(
        paths.where((path) => path == '/api/v1/finances/summary'),
        hasLength(1),
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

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
