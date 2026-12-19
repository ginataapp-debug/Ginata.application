import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/manual_booking_dialog.dart';
import 'package:ginata_app/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  int failures = 0;
  int writes = 0;
  Map? patch;
  setUp(() {
    failures = 0;
    writes = 0;
    patch = null;
    final previous = ApiService.client;
    ApiService.client = MockClient((r) async {
      if (r.url.path.endsWith('/properties')) {
        if (failures > 0) {
          failures--;
          return http.Response('{}', 503);
        }
        return http.Response(
          jsonEncode([
            {'id': 'archived', 'name': 'Archived villa', 'status': 'archived'},
            {
              'id': 'p',
              'name': 'Garden',
              'status': 'active',
              'default_nightly_rate': 4000,
              'max_guests': 2,
            },
          ]),
          200,
        );
      }
      if (r.url.path.endsWith('/check-conflicts')) {
        return http.Response('{"has_conflict":false,"conflicts":[]}', 200);
      }
      if (r.method == 'PATCH') {
        patch = jsonDecode(r.body);
        return http.Response('{"primary_guest_id":"new"}', 200);
      }
      writes++;
      return http.Response('{}', 200);
    });
    addTearDown(() {
      ApiService.client.close();
      ApiService.client = previous;
    });
  });
  Future<void> open(WidgetTester t, {Map<String, dynamic>? data}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ManualBookingDialog(initialData: data)),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('retry after property failure on small phone', (t) async {
    failures = 1;
    await open(t);
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.text('Garden'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('a new booking skips archived listings', (t) async {
    await open(t);
    expect(find.text('Garden'), findsWidgets);
    expect(find.text('Archived villa'), findsNothing);
    expect(writes, 0);
  });
  testWidgets('an archived selection cannot silently switch homes', (t) async {
    await open(t, data: {'property_id': 'archived'});
    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(find.text('Confirm Booking'), findsNothing);
    expect(writes, 0);
  });
  testWidgets('missing calendar home never switches to another home', (
    t,
  ) async {
    await open(t, data: {'property_id': 'removed'});
    expect(find.textContaining('no longer available'), findsOneWidget);
    expect(find.text('Confirm Booking'), findsNothing);
    expect(writes, 0);
  });
  testWidgets(
    'a correction sends a scoped guest change without moving the stay',
    (t) async {
      await open(
        t,
        data: {
          'id': 'stay',
          'property_id': 'p',
          'reservation_status': 'confirmed',
          'check_in_date': '2031-01-02',
          'check_out_date': '2031-01-04',
          'primary_guest_id': 'old',
          'primary_guest': {'first_name': 'Sam', 'last_name': 'Test'},
          'nightly_rate': 2000,
        },
      );
      final first = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'First Name *',
      );
      await t.ensureVisible(first);
      await t.enterText(first, 'Alex');
      await t.pumpAndSettle();
      await t.tap(find.text('Save Changes'));
      await t.pumpAndSettle();
      expect(patch?['guest_correction']?['first_name'], 'Alex');
      expect(patch?['guest_correction']?['expected_guest_id'], 'old');
      expect(patch!.containsKey('property_id'), isFalse);
    },
  );
  testWidgets('editing an older walk-in keeps unsupported fields read only', (
    t,
  ) async {
    await open(
      t,
      data: {
        'id': 'r',
        'property_id': 'p',
        'booking_source': 'walk_in',
        'reservation_status': 'checked_in',
        'check_in_date': '2020-01-02',
        'check_out_date': '2020-01-04',
        'nightly_rate': 2000,
      },
    );
    expect(
      t
          .widget<DropdownButton<String>>(
            find.byType(DropdownButton<String>).first,
          )
          .onChanged,
      isNull,
    );
    await t.ensureVisible(find.text('Stay dates'));
    await t.pumpAndSettle();
    await t.tap(find.text('Stay dates'));
    await t.pumpAndSettle();
    expect(find.byType(DateRangePickerDialog), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('offscreen required fields cannot be skipped on submit', (
    t,
  ) async {
    await open(t);
    await t.drag(find.byType(ListView), const Offset(0, -2400));
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm Booking'));
    await t.pumpAndSettle();
    expect(writes, 0);
    expect(find.text('Required'), findsWidgets);
  });

  testWidgets('reject invalid fees and prices before writing a stay', (
    t,
  ) async {
    await open(t);
    Future<void> fill(String label, String value) async {
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );
      await t.ensureVisible(field);
      await t.enterText(field, value);
      await t.pumpAndSettle();
    }

    await fill('First Name *', 'Alex');
    await fill('Last Name *', 'Test');
    await fill('Cleaning Fee', '-20');
    await fill('Nightly Rate (KES) *', 'NaN');
    await t.tap(find.text('Confirm Booking'));
    await t.pumpAndSettle();
    expect(find.text('Invalid amount'), findsNWidgets(2));
    expect(writes, 0);
  });
}
