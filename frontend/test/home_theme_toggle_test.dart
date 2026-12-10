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

  test('muted light theme keeps shared text and surfaces legible', () {
    final theme = buildGinataTheme();
    final surface = theme.colorScheme.surface.computeLuminance();
    final canvas = theme.scaffoldBackgroundColor.computeLuminance();
    final text = GinataColors.textMuted.computeLuminance();

    expect(canvas, lessThan(surface));
    expect(surface, lessThan(0.89));
    expect((canvas + 0.05) / (text + 0.05), greaterThanOrEqualTo(4.5));
  });

  testWidgets('home theme persists light mode choice', (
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
          home: HomeDashboardScreen(onNavigateTab: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Light mode is the only supported theme now
    expect(ThemeController.instance.mode, ThemeMode.light);
  });
}
