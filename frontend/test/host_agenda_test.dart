import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/services/host_agenda.dart';

void main() {
  test(
    'Nairobi switches day exactly at 21:00 UTC, including year rollover',
    () {
      expect(
        hostToday(DateTime.utc(2026, 12, 31, 20, 59, 59)),
        DateTime(2026, 12, 31),
      );
      expect(hostToday(DateTime.utc(2026, 12, 31, 21)), DateTime(2027, 1, 1));
    },
  );
  test(
    'active movements first, every home retained, invalid times left blank',
    () {
      final data = [
        for (final id in ['x', 'b', 'a', 'd', 'e', 'f'])
          {
            'id': id,
            'check_in_date': '2027-01-01',
            'reservation_status': id == 'x'
                ? 'cancelled'
                : id == 'b'
                ? 'checked_in'
                : 'confirmed',
            'check_in_time': id == 'd' ? '33:91' : '10:30:00',
          },
        {
          'id': 'out',
          'reservation_status': 'checked_in',
          'check_out_date': '2027-01-01',
          'check_out_time': '10:30',
        },
        {
          'id': 'later',
          'reservation_status': 'confirmed',
          'check_in_date': '2027-01-02',
        },
      ];
      final a = hostAgenda(data, DateTime(2027, 1, 1));
      expect(a.map((e) => e.stay['id']), ['out', 'a', 'e', 'f', 'd', 'b']);
      expect(a.first.label, 'Departure · 10:30 EAT');
      expect(a[4].label, 'Arrival');
      expect(data.first['id'], 'x');
    },
  );
}
