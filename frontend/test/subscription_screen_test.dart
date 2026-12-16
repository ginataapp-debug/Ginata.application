import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/home_dashboard_screen.dart';
import 'package:ginata_app/screens/subscription_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('paid reminder distinguishes expiry from automatic renewal', () {
    final now = DateTime(2026, 12, 13, 10);
    final end = now.add(const Duration(hours: 3));
    expect(planReminderTitle('premium', end, now, false), startsWith('Premium ends on '));
    expect(planReminderTitle('pro', end, now, true), startsWith('Pro renews on '));
    expect(planReminderTitle('premium', now, now, false), 'Your Premium plan is due');
  });

  testWidgets(
    'plans, entitlements, trial and payment history use backend data on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final previousClient = ApiService.client;
      final previousToken = ApiService.authToken;
      final requests = <http.Request>[];
      var trialStarted = false;
      ApiService.authToken = 'test-host-session';
      ApiService.client = MockClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/subscription/payments')) {
          return _json([
            {
              'id': 'payment-test-001',
              'plan': 'pro',
              'billing_period': 'monthly',
              'amount': '999.00',
              'status': 'successful',
              'mpesa_receipt_number': 'ABC123XYZ',
              'transaction_date': '2026-12-01T10:00:00Z',
            },
          ]);
        }
        if (request.url.path.endsWith('/subscription/trial')) {
          trialStarted = true;
          return _json({'message': 'Your Pro trial has started.'});
        }
        if (request.url.path.endsWith('/subscription')) {
          return _json({
            'plan': trialStarted ? 'trial' : 'starter',
            'status': trialStarted ? 'trialing' : 'active',
            'trial_used': trialStarted,
            'days_left_in_trial': trialStarted ? 7 : null,
            'trial_ends_at': trialStarted ? '2026-12-16T00:00:00Z' : null,
            'plans': [
              {
                'id': 'starter',
                'name': 'Starter',
                'price_kes_monthly': 0,
                'price_kes_annual': 0,
                'max_properties': 1,
                'storage_limit_mb': 100,
                'entitlements': {'google_forms': false},
              },
              {
                'id': 'pro',
                'name': 'Pro',
                'price_kes_monthly': 999,
                'price_kes_annual': 9990,
                'max_properties': 10,
                'storage_limit_mb': 2048,
                'entitlements': {
                  'google_forms': true,
                  'ical_sync': true,
                  'finance_export': true,
                  'logo_upload': true,
                  'custom_branding': true,
                  'custom_documents': true,
                  'staff_accounts': true,
                },
              },
            ],
          });
        }
        return _json({'detail': 'Unexpected request'});
      });
      addTearDown(() {
        ApiService.client.close();
        ApiService.client = previousClient;
        ApiService.authToken = previousToken;
      });

      await tester.pumpWidget(const MaterialApp(home: SubscriptionScreen()));
      for (
        var attempt = 0;
        attempt < 20 && find.text('Start 7-day Pro trial').evaluate().isEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Subscription & Billing'), findsOneWidget);
      expect(find.text('Starter'), findsWidgets);
      expect(find.text('Pro'), findsWidgets);
      expect(find.text('Google Forms check-ins'), findsWidgets);
      if (kIsWeb) {
        expect(find.byType(SelectableText), findsWidgets);
        expect(find.text('Choose Pro'), findsNothing);
      } else {
        expect(
          find.textContaining('handled through the Ginata website'),
          findsOneWidget,
        );
      }
      expect(find.text('Confirm & pay'), findsNothing);
      expect(find.textContaining('M-Pesa checkout'), findsNothing);

      Future<void> scrollTo(Finder target, {required bool down}) async {
        for (
          var attempt = 0;
          attempt < 20 && target.evaluate().isEmpty;
          attempt++
        ) {
          await tester.drag(
            find.byType(ListView).first,
            Offset(0, down ? -400 : 400),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.tap(find.text('Start 7-day Pro trial'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(trialStarted, isTrue);
      expect(
        requests.where(
          (request) =>
              request.method == 'POST' &&
              request.url.path.endsWith('/subscription/trial'),
        ),
        hasLength(1),
      );
      await scrollTo(find.text('Your trial includes Pro features'), down: true);
      expect(find.text('Start 7-day Pro trial'), findsNothing);
      expect(find.text('Your trial includes Pro features'), findsOneWidget);
      await scrollTo(find.textContaining('ABC123XYZ'), down: true);
      expect(find.textContaining('ABC123XYZ'), findsOneWidget);
    },
  );
}
