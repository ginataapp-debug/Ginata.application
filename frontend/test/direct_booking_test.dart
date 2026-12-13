import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/direct_booking.dart';
import 'package:ginata_app/screens/property_utils.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late http.Client previous;
  setUp(() {
    previous = ApiService.client;
  });
  tearDown(() {
    ApiService.client.close();
    ApiService.client = previous;
  });
  testWidgets('share works on a small phone and settings require the flag', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    bool enabled = false;
    ApiService.client = MockClient((request) async {
      if (request.url.path.endsWith('/share-link')) {
        return http.Response('{"url":"https://example.com/stay/sample"}', 200);
      }
      expect(directBooking, isTrue);
      expect(request.url.path, endsWith('/properties/a/booking-settings'));
      if (request.method == 'PATCH') {
        enabled = jsonDecode(request.body)['enabled'];
      }
      return http.Response(jsonEncode({'enabled': enabled}), 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPropertyShare(context, {
                'id': 'a',
                'name': 'Garden Villa',
              }),
              child: const Text('Share'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Share on WhatsApp'), findsOneWidget);
    expect(find.text('Preview listing'), findsOneWidget);
    expect(
      find.byType(SwitchListTile),
      directBooking ? findsOneWidget : findsNothing,
    );
    if (directBooking) {
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(enabled, isTrue);
    }
    expect(tester.takeException(), isNull);
  });
  for (final scenario in ['accept', 'decline', 'conflict']) {
    testWidgets('owner confirms decision before $scenario and refreshes', (
      tester,
    ) async {
      var decisions = 0;
      var reads = 0;
      final approve = scenario != 'decline';
      ApiService.client = MockClient((request) async {
        if (request.method == 'GET') {
          reads++;
          expect(request.url.queryParameters['status'], 'pending');
          return http.Response(
            jsonEncode(
              decisions > 0
                  ? []
                  : [
                      {
                        'id': 'sample',
                        'name': 'Demo Guest',
                        'reference': 'GR-01',
                        'email': 'guest@example.com',
                        'phone': '0000000',
                        'property_name': 'Garden Villa',
                        'guests': 1,
                        'check_in': '2027-04-01',
                        'check_out': '2027-04-04',
                        'currency': 'KES',
                        'total': '27000.00',
                      },
                    ],
            ),
            200,
          );
        }
        decisions++;
        expect(request.method, 'POST');
        expect(
          request.url.path,
          endsWith(
            '/booking-requests/sample/${approve ? 'accept' : 'decline'}',
          ),
        );
        if (scenario == 'conflict') {
          return http.Response('{"detail":"occupied"}', 409);
        }
        return http.Response(
          jsonEncode({'status': approve ? 'accepted' : 'declined'}),
          200,
        );
      });
      await tester.pumpWidget(const MaterialApp(home: BookingRequestsScreen()));
      await tester.pumpAndSettle();
      final action = find.text(approve ? 'Accept' : 'Decline');
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(decisions, 0);
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text(approve ? 'Confirm stay' : 'Decline request'));
      await tester.pumpAndSettle();
      expect(decisions, 1);
      expect(reads, 2);
      expect(
        find.textContaining(
          scenario == 'conflict'
              ? 'Availability or request status changed'
              : approve
              ? 'Stay confirmed'
              : 'Request declined',
        ),
        findsOneWidget,
      );
    });
  }
}
