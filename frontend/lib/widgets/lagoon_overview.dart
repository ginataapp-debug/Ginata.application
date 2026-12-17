import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class LagoonOverview extends StatelessWidget {
  const LagoonOverview({
    super.key,
    required this.host,
    required this.today,
    required this.online,
    required this.gross,
    required this.collected,
    required this.pending,
    required this.profit,
    required this.period,
    required this.loading,
    required this.stays,
    required this.onNavigate,
  });
  final String host, period;
  final DateTime today;
  final bool? online;
  final bool loading;
  final double gross, collected, pending, profit;
  final List<dynamic> stays;
  final ValueChanged<int> onNavigate;

  static const wash = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment(.6, -.4),
    colors: [Color(0xffb5e2da), Color(0xffeaf5f5)],
  );
  static const _ink = Color(0xff133e3c),
      _muted = Color(0xff386562),
      _teal = Color(0xff005655),
      _paper = Color(0xffeaf5f5);
  static const _edge = Color(0xff96c7c2);
  static const _small = TextStyle(fontSize: 12, color: _muted);
  static final _format = NumberFormat('#,##0.##', 'en_US');
  Widget _tile(Widget child, {bool dark = false, VoidCallback? tap}) {
    return Material(
      color: dark ? _teal : _paper,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: _edge),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: tap,
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      ),
    );
  }

  Widget _amount(
    String title,
    double value,
    String detail, {
    bool dark = false,
  }) {
    final color = dark ? Colors.white : _ink;
    final minor = _small.copyWith(color: dark ? Colors.white : _muted);
    return _tile(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            style: minor.copyWith(
              fontWeight: dark ? FontWeight.bold : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Text('KES', style: minor.copyWith(fontSize: 10)),
          Text(
            loading ? '…' : _format.format(value),
            style: TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w600,
              letterSpacing: -.7,
              color: color,
            ),
          ),
          const SizedBox(height: 8),
          Text(detail, style: minor),
        ],
      ),
      dark: dark,
      tap: () => onNavigate(4),
    );
  }

  Widget _guest(dynamic stay) {
    final guest = stay['primary_guest'] ?? {};
    final first = (guest['first_name'] ?? '').toString().trim();
    final last = (guest['last_name'] ?? '').toString().trim();
    final name = '$first $last'.trim();
    final initials = [first, last]
        .where((v) => v.isNotEmpty)
        .map((v) => v.characters.first)
        .join()
        .toUpperCase();
    final departing = DateUtils.isSameDay(
      DateTime.tryParse('${stay['check_out_date']}'),
      today,
    );
    final tag = switch (stay['reservation_status']) {
      'checked_out' => 'Checked out',
      'checked_in' when !departing => 'Checked in',
      _ => departing ? 'Departing' : 'Arriving',
    };
    final count = stay['number_of_guests'];
    final property = stay['property']?['name'] ?? 'Residence';
    final subtitle = count == null
        ? '$property'
        : '$property · $count ${count == 1 ? 'guest' : 'guests'}';
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: departing ? const Color(0xfffae6d6) : const Color(0xffdeebdc),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        tag,
        style: _small.copyWith(
          color: departing ? const Color(0xff764420) : const Color(0xff345737),
        ),
      ),
    );
    return InkWell(
      onTap: () => onNavigate(3),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: LayoutBuilder(
          builder: (context, box) {
            final stack =
                box.maxWidth < MediaQuery.textScalerOf(context).scale(300);
            return Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: departing
                      ? const Color(0xffece0d4)
                      : const Color(0xffdbe5da),
                  child: Text(initials.isEmpty ? 'G' : initials, style: _small),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Guest' : name,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(subtitle, style: _small),
                      if (stack) ...[const SizedBox(height: 5), badge],
                    ],
                  ),
                ),
                if (!stack) badge,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = stays.length;
    final figures = [gross, collected, pending];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          children: [
            Text(
              DateFormat('EEEE, d MMMM').format(today).toUpperCase(),
              style: _small.copyWith(letterSpacing: .8),
            ),
            Text(
              online == true
                  ? '● All in view'
                  : loading
                  ? 'Loading…'
                  : 'Updates unavailable',
              style: _small,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'A good day to host, $host '),
              const WidgetSpan(
                child: Icon(
                  Icons.wb_sunny_outlined,
                  color: Color(0xff946328),
                  size: 21,
                ),
              ),
            ],
          ),
          style: const TextStyle(
            fontSize: 25,
            letterSpacing: -.8,
            color: _ink,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'Here’s how your spaces are doing today.',
          style: TextStyle(color: _muted, fontSize: 14),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, box) {
            final maxLen = figures
                .map((x) => _format.format(x).length)
                .reduce((a, b) => a > b ? a : b);
            final width = MediaQuery.textScalerOf(
              context,
            ).scale(145.0 + (maxLen - 7).clamp(0, 30) * 15);
            final tiles = [
              _amount('Booking value', gross, period, dark: true),
              _amount(
                'Payments received',
                collected,
                gross > 0
                    ? '${(100 * collected / gross).round()}% collected'
                    : period,
              ),
              _amount(
                'Balance to collect',
                pending,
                pending > 0
                    ? 'Follow up in Finances'
                    : pending < 0
                    ? 'Credit balance'
                    : 'No balance due',
              ),
            ];
            if (box.maxWidth >= 3 * width + 16) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final tile in tiles) ...[
                      if (tile != tiles.first) const SizedBox(width: 8),
                      Expanded(child: tile),
                    ],
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tiles.first,
                const SizedBox(height: 8),
                if (box.maxWidth >= 2 * width + 8)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tiles[1]),
                        const SizedBox(width: 8),
                        Expanded(child: tiles[2]),
                      ],
                    ),
                  )
                else ...[
                  tiles[1],
                  const SizedBox(height: 8),
                  tiles[2],
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        _tile(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                children: [
                  const Text(
                    'Today’s little to-dos',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '$total ${total == 1 ? 'movement' : 'movements'}',
                    style: _small,
                  ),
                ],
              ),
              if (total == 0)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    loading
                        ? 'Loading stays…'
                        : 'No arrivals or departures today.',
                    style: _small,
                  ),
                ),
              for (final stay in stays.take(3)) ...[
                const SizedBox(height: 4),
                _guest(stay),
                const Divider(height: 1, color: Color(0xffcfe3df)),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => onNavigate(2),
                  child: Text(
                    total > 3
                        ? 'View all $total in Calendar →'
                        : 'Open Calendar →',
                  ),
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => onNavigate(4),
          child: Text(
            loading
                ? 'Finances'
                : 'Projected net profit · KES ${_format.format(profit)} →',
          ),
        ),
      ],
    );
  }
}
