import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/admin_dashboard_screen.dart';
import 'package:ginata_app/screens/admin_login_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:ginata_app/theme/ginata_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Super Admin sign-in action remains legible in light mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final theme = buildGinataTheme();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: const AdminLoginScreen(onLoginSuccess: _noop),
      ),
    );

    final buttonFinder = find.widgetWithText(
      FilledButton,
      'Sign in to console',
    );
    final button = tester.widget<FilledButton>(buttonFinder);
    expect(
      button.style!.backgroundColor!.resolve({}),
      theme.colorScheme.primary,
    );
    expect(
      button.style!.foregroundColor!.resolve({}),
      theme.colorScheme.onPrimary,
    );
  });

  testWidgets('overview opens while secondary admin data is still loading', (
    tester,
  ) async {
    final previous = ApiService.client;
    final audit = Completer<http.Response>();
    ApiService.client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/admin/audit-logs')) return audit.future;
      if (path.endsWith('/admin/dashboard')) {
        return _json({'total_organizations': 7});
      }
      if (path.endsWith('/admin/reports') || path.endsWith('/admin/revenue')) {
        return _json({});
      }
      return _json([]);
    });
    addTearDown(() {
      ApiService.client.close();
      ApiService.client = previous;
    });
    await tester.pumpWidget(const MaterialApp(home: AdminDashboardScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Platform overview'), findsOneWidget);
    expect(
      find.text('7 organisations · 0 hosts · 0 properties'),
      findsOneWidget,
    );
    audit.complete(_json([]));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Super Admin loads backend data and all tabs fit phone and desktop',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final previousClient = ApiService.client;
      final previousToken = ApiService.authToken;
      final requests = <http.Request>[];
      ApiService.authToken = 'test-admin-session';
      ApiService.client = MockClient((request) async {
        requests.add(request);
        if (request.headers['authorization'] != 'Bearer test-admin-session') {
          return _json({'detail': 'Missing admin session'});
        }
        if (request.url.path.endsWith('/admin/dashboard')) {
          return _json({
            'total_organizations': 3,
            'total_hosts': 5,
            'total_properties': 8,
            'verified_revenue': 12000,
            'projected_monthly_recurring_revenue': 4500,
            'trials_expiring_soon': 1,
            'monthly_collections': 2200,
            'active_organizations': 3,
            'active_properties': 7,
            'active_trials': 1,
            'pending_payments': 0,
          });
        }
        if (request.url.path.endsWith('/admin/reports') ||
            request.url.path.endsWith('/admin/revenue')) {
          return _json({});
        }
        return _json([]);
      });
      addTearDown(() {
        ApiService.client.close();
        ApiService.client = previousClient;
        ApiService.authToken = previousToken;
      });

      await tester.pumpWidget(const MaterialApp(home: AdminDashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Ginata Super Admin'), findsOneWidget);
      expect(
        find.text('3 organisations · 5 hosts · 8 properties'),
        findsOneWidget,
      );
      expect(
        requests.map((request) => request.url.path).toSet(),
        containsAll([
          '/api/v1/admin/dashboard',
          '/api/v1/admin/reports',
          '/api/v1/admin/revenue',
          '/api/v1/admin/organizations',
          '/api/v1/admin/payments/manual',
          '/api/v1/admin/plans',
          '/api/v1/admin/settings',
          '/api/v1/admin/users',
          '/api/v1/admin/properties',
          '/api/v1/admin/subscriptions',
          '/api/v1/admin/audit-logs',
        ]),
      );

      await tester.tap(find.text('Manage hosts'));
      await tester.pumpAndSettle();
      final tabsController = DefaultTabController.of(
        tester.element(find.byType(TabBar)),
      );
      expect(tabsController.index, 2);
      tabsController.index = 0;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Manage organisations'));
      await tester.pumpAndSettle();
      expect(tabsController.index, 1);

      const tabs = [
        'Overview',
        'Organisations',
        'Users & Staff',
        'Properties',
        'Subscriptions',
        'Trials',
        'Payments',
        'Plans',
        'Revenue',
        'Reports',
        'Audit History',
        'Settings',
      ];
      for (final label in tabs) {
        final tab = find.text(label).first;
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Tab: $label on phone');
      }

      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpAndSettle();
      for (final label in tabs) {
        final tab = find.text(label).first;
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        final exception = tester.takeException();
        expect(exception, isNull, reason: 'Tab: $label on desktop');
      }
    },
  );
}

void _noop() {}
