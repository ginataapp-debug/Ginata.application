import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/unified_calendar_screen.dart';
import 'package:ginata_app/screens/workspace_tour.dart';

void main() {
  test('Only active homes and active units accept new bookings', () {
    final homes = [
      for (final state in ['archived', 'maintenance', 'inactive'])
        {'id': state, 'status': state},
      {'id': 'closed', 'units': [{'id': 'x', 'status': 'inactive'}]},
      {
        'id': 'open',
        'status': 'active',
        'units': [
          {'id': 'a', 'status': 'maintenance'},
          {'id': 'b', 'status': 'active'},
        ],
      },
    ];
    final result = availableCalendarHomes(
      homes, [], DateTime(2027, 1, 1), DateTime(2027, 1, 2),
    );
    expect(result.single['id'], 'open');
    expect(result.single['availableUnit'], 'b');
    expect(homes.last['units'], hasLength(2));
  });

  test('Availability checks every night per home and unit', () {
    final homes = [
      {'id': 'a'},
      {
        'id': 'b',
        'units': [
          {'id': '1'},
          {'id': '2'},
        ],
      },
      {'id': 'c'},
    ];
    Map<String, dynamic> stay(String id, int start, int end, {String? unit}) =>
        {
          'property_id': id,
          'unit_id': unit,
          'check_in_date': DateTime(2027, 1, start).toIso8601String(),
          'check_out_date': DateTime(2027, 1, end).toIso8601String(),
        };
    final entries = [
      stay('a', 1, 4),
      stay('b', 1, 3, unit: '1'),
      stay('c', 1, 2),
      {...stay('c', 2, 4), 'reservation_status': 'cancelled'},
    ];
    List<Map<String, dynamic>> open() => availableCalendarHomes(
      homes,
      entries,
      DateTime(2027, 1, 2),
      DateTime(2027, 1, 4),
    );
    expect(open().map((p) => p['id']), ['b', 'c']);
    expect(open().first['availableUnit'], '2');
    entries.add(stay('b', 3, 4, unit: '2'));
    expect(open().single['id'], 'c');
    entries.add({...stay('c', 3, 5), 'block': {}});
    expect(open(), isEmpty);
  });
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets('Guest details and actions at $size', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var hit = 0;
      await t.pumpWidget(
        MaterialApp(
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(1.4)),
            child: w!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: c,
                  isScrollControlled: true,
                  showDragHandle: true,
                  useSafeArea: true,
                  builder: (_) => BookingOverview(
                    guest: 'A very long name for a visiting guest',
                    home: 'Acacia Garden Villa overlooking the Indian Ocean',
                    channel: 'Booking.com',
                    status: 'confirmed',
                    start: DateTime(2027),
                    end: DateTime(2027, 1, 8),
                    nights: 7,
                    total: 'KES 15,000,000',
                    paid: 'KES 2,000,000',
                    balance: 'KES 13,000,000',
                    formComplete: false,
                    conflict: true,
                    onEdit: () => hit++,
                    onPayment: () => hit++,
                    onInvoice: () => hit++,
                    onCancel: () => hit++,
                  ),
                ),
                child: const Text('View'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('View'));
      await t.pumpAndSettle();
      for (final label in ['Edit booking', 'Cancel stay']) {
        final f = find.text(label);
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }
      expect(hit, 2);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Jump to calendar from topics', (t) async {
    GuideTarget? selected;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showWorkspaceTour(
                c,
                staff: false,
                onOpen: (v) => selected = v,
              ),
              child: const Text('Guide'),
            ),
          ),
        ),
      ),
    );
    for (final f in [
      find.text('Guide'),
      find.textContaining('Topics'),
      find.text('Protect your dates'),
      find.text('Calendar'),
    ]) {
      await t.ensureVisible(f);
      await t.tap(f);
      await t.pumpAndSettle();
    }
    expect(selected, GuideTarget.calendar);
  });
}
