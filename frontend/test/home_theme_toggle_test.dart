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

  test('Eclipse uses readable neutral type on cards, buttons and labels', () {
    final theme = buildGinataTheme(GinataAppearance.eclipse);
    final colors = theme.colorScheme;
    expect(theme.brightness, Brightness.dark);
    for (final pair in [
      (colors.onSurface, colors.surface),
      (colors.onSurfaceVariant, colors.surfaceContainerHighest),
      (colors.onPrimary, colors.primary),
      (colors.onSecondary, colors.secondary),
      (colors.onPrimaryContainer, colors.primaryContainer),
      (colors.onError, colors.error),
    ]) {
      final luminance = [pair.$1.computeLuminance(), pair.$2.computeLuminance()]..sort();
      expect((luminance.last + .05) / (luminance.first + .05), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('portfolio text contrasts at every gradient stop in every theme', (
    tester,
  ) async {
    final original = ApiService.client;
    addTearDown(() {
      ApiService.client.close();
      ApiService.client = original;
      tester.view.reset();
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 3200);
    ApiService.client = MockClient((request) async {
      final body = switch (request.url.pathSegments.last) {
        'properties' => [
          {'id': 'p', 'name': 'House'},
        ],
        'reservations' => [],
        _ => {},
      };
      return http.Response(jsonEncode(body), 200);
    });
    for (final theme in GinataAppearance.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(theme),
          home: HomeDashboardScreen(onNavigateTab: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      final heading = find.text('YOUR PORTFOLIO');
      final card = tester.widget<Container>(
        find.ancestor(of: heading, matching: find.byType(Container)).first,
      );
      final gradient = (card.decoration! as BoxDecoration).gradient!;
      for (final label in [heading, find.text('1 Property Managed')]) {
        final ink = tester.widget<Text>(label).style!.color!;
        for (final stop in gradient.colors) {
          final levels = [
            Color.alphaBlend(ink, stop).computeLuminance(),
            stop.computeLuminance(),
          ]..sort();
          expect(
            (levels.last + .05) / (levels.first + .05),
            greaterThanOrEqualTo(4.5),
            reason: '$theme on $stop',
          );
        }
      }
    }
  });

  test('all five appearances are distinct and persist locally', () async {
    final controller = ThemeController.instance;
    await controller.load();
    expect(controller.appearance, GinataAppearance.classic);
    final backgrounds = GinataAppearance.values
        .map((choice) => buildGinataTheme(choice).scaffoldBackgroundColor)
        .toSet();
    expect(backgrounds, hasLength(5));
    for (final choice in GinataAppearance.values) {
      await controller.setAppearance(choice);
      await controller.load();
      expect(controller.appearance, choice);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ThemeController.preferenceKey, 'lagoon');
    await controller.load();
    expect(controller.appearance.label, 'Lagoon House');
    final lagoon = buildGinataTheme(controller.appearance);
    expect(lagoon.extension<GinataFinish>()!.lagoon, isTrue);
    expect(lagoon.textTheme.titleLarge!.fontFamily, 'Ginata Sans');
    final card = lagoon.cardTheme.shape! as RoundedRectangleBorder;
    expect(card.side.color, lagoon.colorScheme.outlineVariant);
    await controller.setAppearance(GinataAppearance.classic);
  });

  testWidgets(
    'a completed stay stays in the schedule without counting as occupied',
    (tester) async {
      final original = ApiService.client;
      addTearDown(() {
        ApiService.client.close();
        ApiService.client = original;
        tester.view.reset();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 734);
      final today = DateTime.now();
      ApiService.client = MockClient((r) async {
        final body = switch (r.url.path) {
          '/api/v1/reservations' => [
            {
              'primary_guest': {'first_name': 'Test', 'last_name': 'Guest'},
              'reservation_status': 'checked_out',
              'total_amount': 90000000,
              'check_in_date': today.toIso8601String().split('T').first,
              'check_out_date': today
                  .add(const Duration(days: 1))
                  .toIso8601String()
                  .split('T')
                  .first,
            },
          ],
          '/api/v1/properties' => [
            {'id': 'p', 'name': 'House'},
          ],
          _ => {},
        };
        return http.Response(jsonEncode(body), 200);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: buildGinataTheme(),
          home: HomeDashboardScreen(onNavigateTab: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      // On compact devices the seasonal header can put the summary offscreen.
      await tester.scrollUntilVisible(
        find.textContaining('0 active stays'), 140,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('0 active stays'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Checked out'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Checked out'), findsOneWidget);
    },
  );

  testWidgets(
    'a dismissed plan notice stays hidden until the billing period changes',
    (tester) async {
      var end = DateTime.now().add(const Duration(days: 4));
      final previous = ApiService.client;
      ApiService.client = MockClient((r) async {
        final result = switch (r.url.pathSegments.last) {
          'properties' || 'reservations' => [],
          'subscription' => {
            'plan': 'premium',
            'status': 'active',
            'current_period_end': end.toIso8601String(),
          },
          _ => {},
        };
        return http.Response(jsonEncode(result), 200);
      });
      addTearDown(() {
        ApiService.client.close();
        ApiService.client = previous;
      });
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: HomeDashboardScreen(key: UniqueKey(), onNavigateTab: (_) {}),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open();
      final close = find.byTooltip('Dismiss plan reminder');
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(close, findsNothing);
      await open();
      expect(close, findsNothing);
      end = end.add(const Duration(days: 1));
      await open();
      expect(close, findsOneWidget);
    },
  );

  testWidgets('dashboard avatar opens the picture editor', (tester) async {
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
          theme: buildGinataTheme(ThemeController.instance.appearance),
          home: HomeDashboardScreen(onNavigateTab: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(ThemeController.instance.appearance, GinataAppearance.classic);
    await tester.tap(find.byTooltip('Profile picture'));
    await tester.pumpAndSettle();
    expect(find.text('Choose photo'), findsOneWidget);
    Navigator.of(tester.element(find.text('Choose photo'))).pop();
    await tester.pumpAndSettle();
    await ThemeController.instance.setAppearance(GinataAppearance.sage);
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    expect(find.text('Today’s schedule'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await ThemeController.instance.setAppearance(GinataAppearance.classic);
  });

  test('profile photo uses the avatar API and clears after removal', () async {
    final oldClient = ApiService.client;
    final oldToken = ApiService.authToken;
    addTearDown(() {
      ApiService.client = oldClient;
      ApiService.authToken = oldToken;
      ApiService.profileAvatar.value = '';
    });
    ApiService.authToken = 'example-session';
    ApiService.client = MockClient((request) async {
      expect(request.url.path, '/api/v1/auth/avatar');
      expect(request.headers['authorization'], 'Bearer example-session');
      if (request.method == 'POST') {
        expect(
          request.headers['content-type'],
          startsWith('multipart/form-data'),
        );
        expect(request.body, contains('filename="profile.png"'));
        return http.Response('{"avatar_url":"/api/v1/media/profile.png"}', 200);
      }
      expect(request.method, 'DELETE');
      return http.Response('{"avatar_url":null}', 200);
    });

    await ApiService.uploadProfileAvatar([1, 2, 3], 'profile.png');
    expect(
      ApiService.profileAvatar.value,
      endsWith('/api/v1/media/profile.png'),
    );
    await ApiService.removeProfileAvatar();
    expect(ApiService.profileAvatar.value, isEmpty);
  });
}
