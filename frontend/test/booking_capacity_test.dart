import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/manual_booking_dialog.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const cases = [
    (name: 'generated unit uses the saved property limit', generated: true, property: 2, unit: 4, editing: false, expected: 2),
    (name: 'custom unit keeps its own higher limit', generated: false, property: 2, unit: 6, editing: false, expected: 6),
    (name: 'property-only edit uses the generated fallback', generated: true, property: null, unit: 4, editing: true, expected: 4),
  ];
  for (final scenario in cases) {
    testWidgets(scenario.name, (tester) async {
      final previous = ApiService.client;
      final mock = MockClient((request) async {
        if (request.url.path.endsWith('/properties')) {
          return http.Response(jsonEncode([
            {
              'id': 'studio', 'name': 'Studio', 'max_guests': scenario.property,
              'units': [{
                'id': 'main', 'name': 'Main Residence', 'max_guests': scenario.unit,
                'is_generated': scenario.generated,
              }],
            },
          ]), 200);
        }
        expect(request.url.path, endsWith('/reservations/check-conflicts'));
        return http.Response('{"has_conflict":false,"conflicts":[]}', 200);
      });
      ApiService.client = mock;
      addTearDown(() {
        ApiService.client = previous;
        mock.close();
      });
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: ManualBookingDialog(
        initialData: scenario.editing ? {'id': 'stay', 'property_id': 'studio'} : null,
      ))));
      await tester.pumpAndSettle();
      final guests = find.byWidgetPredicate((widget) => widget is TextField &&
        widget.decoration?.labelText == 'Guests (max ${scenario.expected}) *');
      final bookingFields = find.descendant(
        of: find.byType(ListView), matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(guests, 180, scrollable: bookingFields);
      expect(guests, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
