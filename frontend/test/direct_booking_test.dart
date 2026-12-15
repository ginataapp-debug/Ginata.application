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
  testWidgets('past decisions show email acceptance without action buttons', (
    tester,
  ) async {
    ApiService.client = MockClient((request) async {
      if (request.url.queryParameters['status'] != 'accepted') {
        return http.Response('[]', 200);
      }
      return http.Response(
        jsonEncode([
          {
            'id': 'closed',
            'mail_events': [
              {
                'kind': 'guest_accepted',
                'status': 'provider_accepted',
                'attempts': 1,
              },
            ],
          },
        ]),
        200,
      );
    });
    await tester.pumpWidget(const MaterialApp(home: BookingRequestsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accepted'));
    await tester.pumpAndSettle();
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Decline'), findsNothing);
    await tester.tap(find.text('Email status'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Accepted by email provider'), findsOneWidget);
    expect(find.textContaining('Delivered'), findsNothing);
  });
  testWidgets('older requests load from the last visible request', (
    tester,
  ) async {
    final cursors = <String?>[];
    ApiService.client = MockClient((request) async {
      final query = request.url.queryParameters;
      cursors.add(query['before']);
      final start = query['before'] == null ? 0 : 20;
      return http.Response(
        jsonEncode(
          List.generate(
            start == 0 ? 21 : 1,
            (i) => {
              'id': 'req-${start + i}',
              'reference': 'REF-${start + i}',
              'property_name': 'Home',
            },
          ),
        ),
        200,
      );
    });
    await tester.pumpWidget(const MaterialApp(home: BookingRequestsScreen()));
    await tester.pumpAndSettle();
    final more = find.text('Load older requests');
    await tester.scrollUntilVisible(
      more,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(cursors, [null, 'req-19']);
    expect(more, findsNothing);
    expect(find.textContaining('REF-20'), findsOneWidget);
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
  for (final scenario in ['accept', 'decline', 'conflict', 'with form']) {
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
                        'can_email_check_in_form': scenario != 'conflict',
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
        expect(jsonDecode(request.body), {
          if (scenario == 'with form') 'include_check_in_form': true,
        });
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
      final option = find.text('Include private check-in form');
      if (scenario == 'with form') {
        await tester.ensureVisible(option);
        await tester.tap(option);
        await tester.pumpAndSettle();
      } else if (scenario == 'conflict' || !approve) {
        expect(option, findsNothing);
      }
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

  testWidgets('expired history shows deadline without decision buttons', (
    tester,
  ) async {
    ApiService.client = MockClient((request) async {
      if (request.url.queryParameters['status'] != 'expired') {
        return http.Response('[]', 200);
      }
      return http.Response(
        jsonEncode([
          {
            'reference': 'GR-EXPIRED',
            'expires_at': '2026-12-15T12:00:00Z',
            'property_name': 'Garden',
          },
        ]),
        200,
      );
    });
    await tester.pumpWidget(const MaterialApp(home: BookingRequestsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expired'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GR-EXPIRED'), findsOneWidget);
    expect(find.textContaining('Expired ·'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    expect(find.text('Decline'), findsNothing);
  });
}
