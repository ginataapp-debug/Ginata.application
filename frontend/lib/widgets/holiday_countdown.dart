import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const _gold = Color(0xffffdb91);
const _cream = Color(0xfffff9ee);

/// One holiday season only. Kenya is UTC+3 throughout this period.
class HolidayCountdown extends StatefulWidget {
  const HolidayCountdown({super.key, this.now = DateTime.now});

  final DateTime Function() now;

  @override
  State<HolidayCountdown> createState() => _HolidayCountdownState();
}

class _HolidayCountdownState extends State<HolidayCountdown>
    with WidgetsBindingObserver {
  static final _opening = DateTime.utc(2026, 11, 30, 21);
  static final _midnight = DateTime.utc(2026, 12, 31, 21);
  static final _closing = DateTime.utc(2027, 1, 7, 21);
  Timer? _timer;
  late DateTime _now;
  bool _gift = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (_active) {
      setState(_refresh);
    } else {
      _timer?.cancel();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _refresh();
  }

  void _refresh() {
    _timer?.cancel();
    _now = widget.now();
    if (!_active ||
        !TickerMode.valuesOf(context).enabled ||
        !_now.isBefore(_closing))
      return;
    final next = _now.isBefore(_opening)
        ? _opening
        : _now.isBefore(_midnight)
        ? _now.add(Duration(milliseconds: 1000 - _now.millisecond))
        : _closing;
    _timer = Timer(next.difference(_now), () => setState(_refresh));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_now.isBefore(_opening) || !_now.isBefore(_closing)) {
      return const SizedBox.shrink();
    }
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final seconds = (_midnight.difference(_now).inMilliseconds / 1000).ceil();
    final arrived = seconds <= 0;
    final values = [
      seconds ~/ 86400,
      seconds ~/ 3600 % 24,
      seconds ~/ 60 % 60,
      seconds % 60,
    ];
    const units = ['Days', 'Hours', 'Min', 'Sec'];

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xff08342f), Color(0xff155e52)],
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey((arrived, _gift)),
                    tween: Tween(begin: 0, end: 1),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(seconds: 4),
                    builder: (_, phase, _) =>
                        CustomPaint(painter: _FestiveSky(phase, _gift)),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                child: FractionallySizedBox(
                  widthFactor: .77,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            arrived
                                ? 'With love from Ginata'
                                : 'Ginata  •  2027 countdown',
                            style: const TextStyle(
                              fontFamily: 'Ginata Sans',
                              color: _gold,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            arrived
                                ? 'Happy New Year, 2027!'
                                : 'Merry Christmas!',
                            style: const TextStyle(
                              fontFamily: 'Ginata Serif',
                              color: _cream,
                              fontSize: 23,
                              height: 1.2,
                            ),
                          ),
                          if (!arrived) ...[
                            const SizedBox(height: 10),
                            Semantics(
                              excludeSemantics: true,
                              label:
                                  '${values[0]} days, ${values[1]} hours, ${values[2]} minutes and ${values[3]} seconds until 2027 in Kenya',
                              child: Row(
                                children: [
                                  for (final (i, value) in values.indexed)
                                    Expanded(
                                      child: Container(
                                        margin: const EdgeInsets.only(right: 4),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0x18ffffff),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            ClipRect(
                                              child: FittedBox(
                                                child: AnimatedSwitcher(
                                                  duration: reduceMotion
                                                      ? Duration.zero
                                                      : const Duration(
                                                          milliseconds: 360,
                                                        ),
                                                  transitionBuilder:
                                                      (child, animation) =>
                                                          _rollingDigit(
                                                            child,
                                                            animation,
                                                          ),
                                                  child: Text(
                                                    value.toString().padLeft(
                                                      2,
                                                      '0',
                                                    ),
                                                    key: ValueKey(value),
                                                    style: const TextStyle(
                                                      color: _gold,
                                                      fontFamily: 'Ginata Sans',
                                                      fontSize: 23,
                                                      height: 1.1,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontFeatures: [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            FittedBox(
                                              child: Text(
                                                units[i],
                                                style: const TextStyle(
                                                  color: _cream,
                                                  fontFamily: 'Ginata Sans',
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          if (_gift)
                            Padding(
                              padding: EdgeInsets.only(top: 10),
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  'A wish from Santa ✦ May your homes be full and your mornings slow.',
                                  style: TextStyle(
                                    fontFamily: 'Ginata Sans',
                                    color: _cream,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: .26,
                    heightFactor: 1,
                    child: Semantics(
                      container: true,
                      button: true,
                      expanded: _gift,
                      label: _gift
                          ? 'Close Santa’s wish'
                          : 'Open Santa’s surprise',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _gift = !_gift),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _rollingDigit(Widget child, Animation<double> animation) =>
    AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (_, digit) {
        final t = animation.value;
        final offset = animation.status == AnimationStatus.reverse
            ? -Curves.easeOutCubic.transform(1 - t)
            : 1 - Curves.easeOutCubic.transform(t);
        return FractionalTranslation(
          translation: Offset(0, offset),
          child: digit,
        );
      },
    );

class _FestiveSky extends CustomPainter {
  const _FestiveSky(this.phase, this.gift);
  final double phase;
  final bool gift;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final turn = phase * math.pi * 2;
    for (var i = 0; i < 28; i++) {
      final point = Offset(
        size.width * (.74 + (i * .093 % .26)),
        size.height * (i * .618 % 1),
      );
      paint.color = _cream.withValues(alpha: .5 + .35 * math.sin(turn * 2 + i));
      canvas.drawCircle(point, 1.2, paint);
    }
    final scale = math.min(size.width / 350, size.height / 140);
    canvas.translate(size.width * .864, size.height / 2);
    canvas.scale(scale);
    canvas.translate(0, 2 * math.sin(turn * 2));
    const red = Color(0xffda3842);
    const cocoa = Color(0xff402122);
    void dot(double x, double y, double r, Color c) {
      canvas.drawCircle(Offset(x, y), r, paint..color = c);
    }

    void pill(double x, double y, double w, double h, Color c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y), width: w, height: h),
          Radius.circular(h / 2),
        ),
        paint..color = c,
      );
    }

    canvas.rotate(.06 * math.sin(turn));
    dot(0, 23, 29, red);
    dot(0, 4, 31, _cream);
    dot(0, -4, 24, const Color(0xffbf754b));
    canvas.drawPath(
      Path()
        ..moveTo(-34, -18)
        ..quadraticBezierTo(-26, -68, 7, -52)
        ..lineTo(36, -31)
        ..lineTo(13, -32)
        ..lineTo(30, -18)
        ..close(),
      paint..color = red,
    );
    dot(34, -30 + 3 * math.sin(turn * 3), 7, _cream);
    pill(-2, -20, 64, 12, _cream);
    dot(-16, 1, 5, const Color(0xffef8464));
    dot(16, 1, 5, const Color(0xffef8464));
    dot(-10, -5, 2.4, cocoa);
    pill(10, -5, 5, (gift || phase > .39 && phase < .45) ? 1.6 : 5, cocoa);
    dot(0, 12, 6, cocoa);
    pill(-8, 7, 19, 10, Colors.white);
    pill(8, 7, 19, 10, Colors.white);
    dot(0, 2, 5, const Color(0xffffae79));
    // A tiny wrapped parcel opens into a heart.
    if (gift) {
      canvas.drawPath(
        Path()
          ..moveTo(0, 54)
          ..cubicTo(-31, 32, -8, 23, 0, 35)
          ..cubicTo(8, 23, 31, 32, 0, 54),
        paint..color = _gold,
      );
    } else {
      pill(0, 44, 28, 19, _gold);
      pill(0, 35, 32, 6, const Color(0xffffb041));
      pill(0, 43, 5, 22, red);
      dot(-4, 30, 4, red);
      dot(4, 30, 4, red);
    }
    for (final side in [-1.0, 1.0]) {
      dot(side * 21, 40, 8, _cream);
      dot(side * 18, 41, 7, const Color(0xffb62730));
    }
  }

  @override
  bool shouldRepaint(_FestiveSky oldDelegate) =>
      phase != oldDelegate.phase || gift != oldDelegate.gift;
}
