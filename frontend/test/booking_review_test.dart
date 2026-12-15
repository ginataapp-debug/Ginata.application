import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/calendar_hold.dart';
import 'package:ginata_app/screens/share_homes.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final homes = [
    {'id': 'garden', 'name': 'Garden House', 'status': 'active'},
    {'id': 'lake', 'name': 'Lake House', 'status': 'active'},
  ];
  late http.Client original;

  setUp(() => original = ApiService.client);
  tearDown(() {
    ApiService.client.close();
    ApiService.client = original;
  });

  testWidgets('partial release retries the original bounds and key', (
    tester,
  ) async {
    final calls = <http.Request>[];
    ApiService.client = MockClient((request) async {
      calls.add(request);
      if (calls.length == 1) {
        throw http.ClientException('synthetic network failure');
      }
      return http.Response('{"remaining_blocks":[]}', 200);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => manageHold(
                context,
                homes,
                DateTime(2030, 5, 18),
                block: {
                  'id': 'block',
                  'property_id': 'garden',
                  'source': 'manual',
                  'can_release_partially': true,
                  'start_date': '2030-05-18',
                  'end_date': '2030-05-21',
                },
              ),
              child: const Text('Open block'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open block'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose nights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('19').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('19').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unblock nights'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(calls, hasLength(2));
    expect(calls.first.url.path, endsWith('/garden/blocks/block/release'));
    expect(calls.first.headers['idempotency-key'], isNotEmpty);
    expect(
      calls.last.headers['idempotency-key'],
      calls.first.headers['idempotency-key'],
    );
    expect(jsonDecode(calls.last.body), {
      'start_date': '2030-05-19',
      'end_date': '2030-05-20',
      'expected_start_date': '2030-05-18',
      'expected_end_date': '2030-05-21',
    });
  });

  testWidgets(
    'storefront publishing requires confirmation and returns one link',
    (tester) async {
      final calls = <http.Request>[];
      ApiService.client = MockClient((request) async {
        calls.add(request);
        return http.Response(
          '{"id":"storefront","url":"https://preview.example/host/token"}',
          201,
        );
      });
      await tester.pumpWidget(MaterialApp(home: ShareHomes(homes: homes)));
      await tester.pumpAndSettle();
      expect(find.text('Guest view'), findsNWidgets(2));
      await tester.tap(find.text('Garden House'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lake House'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lake House'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Move Lake House to first'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share 2 selected homes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share 2 selected homes'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await tester.tap(find.text('Publish and create link'));
      await tester.pumpAndSettle();
      expect(calls.single.url.path, endsWith('/listing-collections'));
      expect(jsonDecode(calls.single.body), {
        'property_ids': ['lake', 'garden'],
        'publish_selected': true,
      });
      expect(
        find.textContaining('https://preview.example/host/token'),
        findsOneWidget,
      );
      expect(find.text('Preview storefront'), findsOneWidget);
    },
    skip: !storefrontSharing,
  );

  testWidgets(
    'share all confirms only active properties and sends one snapshot',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final calls = <http.Request>[];
      ApiService.client = MockClient((request) async {
        calls.add(request);
        return http.Response(
          '{"id":"storefront","url":"https://preview.example/host/token"}',
          201,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          home: ShareHomes(
            homes: [
              ...homes.reversed,
              {'id': 'secret', 'name': 'Private Villa', 'status': 'inactive'},
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final action in ['Cancel', 'Publish and create link']) {
        await tester.tap(find.text('Share all 2 active homes'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Private Villa'), findsNothing);
        expect(calls, isEmpty);
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }
      expect(jsonDecode(calls.single.body), {
        'all_active_digest':
            'a2cd76dc08572a75c2952097163e46861b548379442c2536e072f6d061c33281',
        'publish_selected': true,
      });
      expect(find.text('Preview storefront'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    skip: !storefrontSharing,
  );
}
