import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/unified_calendar_screen.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';

void main() {
  testWidgets('owner blocks one night and removes it from the calendar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final original = ApiService.client;
    final blocks = <Map<String, dynamic>>[];
    final today = DateUtils.dateOnly(DateTime.now());
    final iso = DateFormat('yyyy-MM-dd');
    ApiService.client = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/properties')) {
        return http.Response('[{"id":"villa","name":"Garden Villa"}]', 200);
      }
      if (path.endsWith('/external-blocks')) {
        return http.Response(jsonEncode(blocks), 200);
      }
      if (request.method == 'POST') {
        expect(path, endsWith('/villa/blocks'));
        final dates = jsonDecode(request.body);
        expect(dates['start_date'], iso.format(today));
        expect(
          dates['end_date'],
          iso.format(DateUtils.addDaysToDate(today, 1)),
        );
        blocks.add({
          ...dates,
          'id': 'block1',
          'property_id': 'villa',
          'source': 'manual',
        });
        return http.Response(jsonEncode(blocks.single), 201);
      }
      if (request.method == 'DELETE') {
        expect(path, endsWith('/villa/blocks/block1'));
        blocks.clear();
        return http.Response('{}', 200);
      }
      return http.Response('[]', 200);
    });
    addTearDown(() {
      ApiService.client.close();
      ApiService.client = original;
    });
    await tester.pumpWidget(
      MaterialApp(home: UnifiedCalendarScreen(onNewBooking: () {})),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Block nights'));
    await tester.tap(find.text('Block nights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Block'));
    await tester.pumpAndSettle();
    expect(blocks, hasLength(1));
    expect(find.text('Blocked'), findsWidgets);
    await tester.ensureVisible(find.text('Unblock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Unblock'));
    await tester.pumpAndSettle();
    expect(blocks, isEmpty);
    expect(find.text('Blocked'), findsNothing);
  });
}
