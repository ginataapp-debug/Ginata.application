import 'package:flutter_test/flutter_test.dart';
import 'package:ginata_app/screens/staff_management_screen.dart';

void main() {
  test('only live pending invitations show in the revoke list', () {
    final now = DateTime.utc(2026, 12, 19, 10);
    final open = {'status': 'pending', 'expires_at': '2026-12-19T10:01:00'};
    final offset = {...open, 'expires_at': '2026-12-19T13:01:00+03:00'};
    expect(pendingStaffInvites([
      open,
      offset,
      {...open, 'status': 'accepted'},
      {...open, 'status': 'revoked'},
      {...open, 'accepted_at': '2026-12-19T09:00:00Z'},
      {...open, 'expires_at': '2026-12-19T10:00:00Z'},
      {...open, 'expires_at': 'invalid'},
      null,
    ], now: now), [open, offset]);
    expect(pendingStaffInvites(null), isEmpty);
  });
}
