/// Calendar-only dates use the Nairobi day, even when the host travels.
DateTime hostToday([DateTime? instant]) {
  final local = (instant ?? DateTime.now()).toUtc().add(
    const Duration(hours: 3),
  );
  return DateTime(local.year, local.month, local.day);
}

class HostMovement {
  final Map stay;
  final bool departure;
  final int? minutes;
  final bool completed;
  const HostMovement(this.stay, this.departure, this.minutes, this.completed);
  String get label {
    final time = minutes;
    final action = departure ? 'Departure' : 'Arrival';
    if (time == null) return action;
    return '$action · ${(time ~/ 60).toString().padLeft(2, '0')}:${(time % 60).toString().padLeft(2, '0')} EAT';
  }
}

int? _minutes(Object? time) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch('$time');
  if (m == null) return null;
  final h = int.parse(m[1]!), minute = int.parse(m[2]!);
  return h < 24 && minute < 60 ? h * 60 + minute : null;
}

/// Keep all homes on the agenda, with uncompleted work before completed work.
List<HostMovement> hostAgenda(Iterable<dynamic> stays, DateTime today) {
  final day = today.toIso8601String().substring(0, 10);
  final events = <HostMovement>[];
  for (final stay in stays.whereType<Map>()) {
    final status = stay['reservation_status'].toString().toLowerCase();
    if (!const {'confirmed', 'checked_in', 'checked_out'}.contains(status))
      continue;
    final out = stay['check_out_date']?.toString().split('T').first == day;
    if (!out && stay['check_in_date']?.toString().split('T').first != day)
      continue;
    events.add(
      HostMovement(
        stay,
        out,
        _minutes(stay[out ? 'check_out_time' : 'check_in_time']),
        status == 'checked_out' || (!out && status == 'checked_in'),
      ),
    );
  }
  events.sort((a, b) {
    if (a.completed != b.completed) return a.completed ? 1 : -1;
    final order = (a.minutes ?? 1440).compareTo(b.minutes ?? 1440);
    if (order != 0) return order;
    if (a.departure != b.departure) return a.departure ? -1 : 1;
    return a.stay['id'].toString().compareTo(b.stay['id'].toString());
  });
  return events;
}
