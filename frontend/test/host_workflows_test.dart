import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/unified_calendar_screen.dart';
import 'package:ginata_app/screens/share_homes.dart';
import 'package:ginata_app/screens/workspace_menu.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';

void main() {
  test('UTF-8 property labels survive missing response charset', () async {
    ApiService.client = MockClient(
      (request) async => http.Response.bytes(
        utf8.encode(
          jsonEncode([
            {'name': 'Riverside · Café — Nairobi 🏡'},
          ]),
        ),
        200,
      ),
    );
    expect(
      (await ApiService.fetchProperties()).single['name'],
      'Riverside · Café — Nairobi 🏡',
    );
  });
  const homes = [
    {'id': 'a', 'name': 'Garden Villa', 'status': 'active'},
    {'id': 'b', 'name': 'Coast House', 'status': 'active'},
  ];
  final iso = DateFormat('yyyy-MM-dd').format;
  final today = DateUtils.dateOnly(DateTime.now());
  late http.Client old;
  setUp(() {
    old = ApiService.client;
  });
  tearDown(() {
    if (old != ApiService.client) ApiService.client.close();
    ApiService.client = old;
  });
  Future<void> show(WidgetTester t, Widget child, {double width = 390}) async {
    t.view.physicalSize = Size(width, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder target) async {
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Finder night(DateTime day) => find.byKey(ValueKey('night-month-${iso(day)}'));
  testWidgets(
    'select last and first night across months, remove unavailable homes, refresh a conflict',
    (t) async {
      final start = DateTime(today.year, today.month + 1, 0);
      final last = DateUtils.addDaysToDate(start, 1);
      final end = DateUtils.addDaysToDate(start, 2);
      var reads = 0, writes = 0;
      ApiService.client = MockClient((r) async {
        if (r.method == 'POST') {
          writes++;
          expect(r.url.path, endsWith('/properties/b/blocks'));
          expect(jsonDecode(r.body), {
            'start_date': iso(start),
            'end_date': iso(end),
          });
          return http.Response('{"detail":"conflict"}', 409);
        }
        if (r.url.path.endsWith('/properties')) {
          return http.Response(jsonEncode(homes), 200);
        }
        if (r.url.path.endsWith('/external-blocks')) {
          reads++;
          return http.Response(
            jsonEncode([
              {
                'id': 'hold',
                'property_id': 'a',
                'source': 'airbnb',
                'start_date': iso(last),
                'end_date': iso(end),
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
      await show(t, UnifiedCalendarScreen(onNewBooking: () {}), width: 320);
      await tap(t, night(start));
      await tap(t, find.byTooltip('Next period'));
      await tap(t, night(last));
      expect(find.textContaining('2 nights'), findsOneWidget);
      expect(find.textContaining('1 of 2 homes'), findsOneWidget);
      await tap(t, find.text('Block nights'));
      expect(find.textContaining('Coast House?'), findsOneWidget);
      await tap(t, find.widgetWithText(FilledButton, 'Block'));
      expect(writes, 1);
      expect(reads, 2);
      expect(find.textContaining('overlap a stay'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('imported blocks cannot be deleted and timeline is reachable', (
    t,
  ) async {
    ApiService.client = MockClient((r) async {
      expect(r.method, 'GET');
      if (r.url.path.endsWith('/properties')) {
        return http.Response(jsonEncode([homes[0]]), 200);
      }
      if (r.url.path.endsWith('/external-blocks')) {
        return http.Response(
          jsonEncode([
            {
              'id': 'external',
              'property_id': 'a',
              'source': 'airbnb',
              'start_date': iso(today),
              'end_date': iso(DateUtils.addDaysToDate(today, 2)),
            },
          ]),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    await show(t, UnifiedCalendarScreen(onNewBooking: () {}), width: 1120);
    final view = find.widgetWithText(ElevatedButton, 'View');
    final face = find.descendant(of: view, matching: find.byType(Material));
    expect(t.getSize(face).width, lessThanOrEqualTo(110));
    expect(t.getSize(face).height, lessThanOrEqualTo(40));
    expect(t.getSize(view).height, greaterThanOrEqualTo(48));
    await tap(t, find.text('View'));
    expect(find.textContaining('original channel'), findsOneWidget);
    expect(find.text('Unblock'), findsNothing);
    await tap(t, find.text('Close'));
    await tap(t, find.byTooltip('Change calendar view'));
    await tap(t, find.text('Timeline'));
    expect(find.textContaining('focus on that home'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('More search finds tools and hides admin for non-admin', (
    t,
  ) async {
    await show(
      t,
      const WorkspaceMenu(name: 'Guest House', admin: false, unread: 3),
      width: 320,
    );
    await t.enterText(find.byType(TextField), 'admin');
    await t.pumpAndSettle();
    expect(find.text('No matching tools. Try another name.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'whatsapp');
    await t.pumpAndSettle();
    expect(find.text('Share homes'), findsOneWidget);
    expect(find.text('Super Admin Console'), findsNothing);
  });
  testWidgets(
    'only active homes are shared and both signed links are shown before sending',
    (t) async {
      ApiService.client = MockClient((r) async {
        final id = r.url.pathSegments.reversed.elementAt(1);
        expect(['a', 'b'], contains(id));
        return http.Response(
          jsonEncode({'url': 'https://ginata.example/stay/$id/sample'}),
          200,
        );
      });
      await show(
        t,
        const ShareHomes(
          homes: [
            ...homes,
            {'id': 'archived', 'name': 'Secret', 'status': 'inactive'},
          ],
        ),
        width: 320,
      );
      expect(find.text('Secret'), findsNothing);
      if (!storefrontSharing) {
        await tap(t, find.text('Share all 2 active homes'));
        final message = t
            .widget<SelectableText>(find.byType(SelectableText))
            .data!;
        expect(message, contains('/stay/a/sample'));
        expect(message, contains('/stay/b/sample'));
        expect(message, isNot(contains('Secret')));
        await tap(t, find.text('Edit selection'));
        await tap(t, find.text('Clear all'));
      }
      await tap(t, find.text('Select all'));
      await tap(t, find.text('Preview 2 links'));
      final text = t.widget<SelectableText>(find.byType(SelectableText)).data!;
      expect(text, contains('/stay/a/sample'));
      expect(text, contains('/stay/b/sample'));
      await tap(t, find.text('Edit selection'));
      await tap(t, find.text('Garden Villa'));
      await tap(t, find.text('Share listing'));
      expect(find.text('Share with guests'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
