import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/home_dashboard_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/theme/theme_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const secureStorageChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
  });

  testWidgets('home theme toggle switches and persists light/dark choice', (
    tester,
  ) async {
    final apiClient = MockClient((request) async {
      switch (request.url.path) {
        case '/':
          return http.Response('{}', 200);
        case '/api/v1/reservations':
        case '/api/v1/properties':
          return http.Response('[]', 200);
        case '/api/v1/finances/summary':
          return http.Response(
            jsonEncode({
              'gross_revenue': 0,
              'collected_revenue': 0,
              'pending_balance': 0,
              'net_operating_profit': 0,
            }),
            200,
          );
        case '/api/v1/subscription':
          return http.Response(
            jsonEncode({'status': 'active', 'plan': 'starter'}),
            200,
          );
        default:
          return http.Response('{"detail":"Unexpected request"}', 404);
      }
    });
    final oldClient = ApiService.client;
    ApiService.client = apiClient;
    addTearDown(() {
      ApiService.client = oldClient;
    });

    await ThemeController.instance.load();
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: ThemeController.instance,
        builder: (context, _) => MaterialApp(
          theme: buildGinataTheme(),
          darkTheme: buildGinataDarkTheme(),
          themeMode: ThemeController.instance.mode,
          home: HomeDashboardScreen(onNavigateTab: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final switchToDark = find.byTooltip('Switch to dark theme');
    expect(switchToDark, findsOneWidget);
    await tester.tap(switchToDark);
    await tester.pumpAndSettle();
    expect(ThemeController.instance.mode, ThemeMode.dark);
    expect(find.byTooltip('Switch to light theme'), findsOneWidget);
    expect(
      (await SharedPreferences.getInstance()).getString('ginata_theme_mode'),
      'dark',
    );
  });
}
