import 'dart:async';

import 'package:flutter/widgets.dart';

/// Kenya time from December 1 through January 7, including suspended sessions.
class HolidayWindow extends StatefulWidget {
  const HolidayWindow({
    super.key,
    required this.builder,
    this.now = DateTime.now,
  });
  static final opening = DateTime.utc(2026, 11, 30, 21);
  static final closing = DateTime.utc(2027, 1, 7, 21);
  final DateTime Function() now;
  final Widget Function(bool festive) builder;
  @override
  State<HolidayWindow> createState() => _HolidayWindowState();
}

class _HolidayWindowState extends State<HolidayWindow>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _festive = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final now = widget.now();
    _festive =
        !now.isBefore(HolidayWindow.opening) &&
        now.isBefore(HolidayWindow.closing);
    if (!now.isBefore(HolidayWindow.closing)) return;
    final next = _festive ? HolidayWindow.closing : HolidayWindow.opening;
    final delay = next.difference(now);
    // Avoid browser timeout overflow when the date is months away.
    _timer = Timer(
      delay > const Duration(days: 14) ? const Duration(days: 14) : delay,
      () => setState(_schedule),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_schedule);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_festive);
}
