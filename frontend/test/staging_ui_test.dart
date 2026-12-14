import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/organization_settings_screen.dart';
import 'package:ginata_app/screens/property_utils.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/widgets/ginata_nav_shell.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:ginata_app/theme/theme_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  setUp(() {
    final old = ApiService.client;
    ApiService.client = MockClient((r) async {
      final data = switch (r.url.pathSegments.last) {
        'branding' => {
          'brand_color': '#FFFFFF',
          'avatar_initials': 'SB',
          'preset_colors': ['#FFFFFF', '#173E35'],
          'entitlements': {'custom_branding': true, 'logo_upload': true},
        },
        'properties' => [
          {'name': 'Café • 1 bedroom – 2 baths · Ng’ong'},
        ],
        'me' => {
          'full_name': 'Example Host',
          'role': 'owner',
          'email': 'host@example.com',
        },
        _ => {'name': 'Sunbird House', 'country': 'Kenya', 'city': 'Nairobi'},
      };
      return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
    });
    addTearDown(() {
      ApiService.client.close();
      ApiService.client = old;
    });
  });
  test(
    'UTF-8 API bytes survive missing charset and property counts are readable',
    () async {
      expect(
        (await ApiService.fetchProperties()).single['name'],
        'Café • 1 bedroom – 2 baths · Ng’ong',
      );
      expect(propertyCount('1.0', 'bathroom'), '1 bathroom');
      expect(propertyCount('2', 'guest'), '2 guests');
      expect(propertyCount(null, 'bedroom'), 'Unknown bedroom count');
    },
  );
  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(740, 360),
    const Size(800, 1000),
    const Size(1366, 768),
  ]) {
    testWidgets('navigation, keyboard and identity at $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      for (final mode in GinataAppearance.values) {
        String? route;
        await t.pumpWidget(
          MaterialApp(
            theme: buildGinataTheme(mode),
            home: GinataNavShell(
              currentRoute: '/calendar',
              onRouteChange: (v) => route = v,
              screens: const {},
              child: const SizedBox(),
            ),
          ),
        );
        await t.pumpAndSettle();
        if (size.width < 760) {
          expect(find.byType(NavigationBar), findsOneWidget);
          await t.tap(find.byIcon(Icons.domain_outlined));
          expect(route, '/properties');
          t.view.viewInsets = const FakeViewPadding(bottom: 200);
          await t.pumpAndSettle();
          expect(find.byType(NavigationBar), findsNothing);
          t.view.resetViewInsets();
          await t.pumpAndSettle();
        } else {
          expect(find.byType(NavSidebar), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(size.width == 320 ? 1.35 : 1),
            ),
            child: const OrganizationSettingsScreen(),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Business profile'), findsOneWidget);
      // The owner name and business name are separate. Only Profile edits the latter.
      await t.enterText(find.byType(TextField).first, 'Test Owner');
      await t.tap(find.text('Identity'));
      await t.pumpAndSettle();
      expect(find.text('Sunbird House'), findsOneWidget);
      expect(t.widget<Text>(find.text('SB').first).style!.color, Colors.black);
      await t.tap(find.text('Account'));
      await t.pumpAndSettle();
      expect(find.text('Example Host'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
