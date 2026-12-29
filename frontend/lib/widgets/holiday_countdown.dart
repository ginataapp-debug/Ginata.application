import '../widgets/holiday_snow.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/holiday_window.dart';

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
  static final _opening = HolidayWindow.opening;
  static final _midnight = DateTime.utc(2026, 12, 31, 21);
  static final _closing = HolidayWindow.closing;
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
        !_now.isBefore(_closing)) {
      return;
    }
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
      child: HolidaySnow(child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff031e26), Color(0xff09403c), Color(0xff0d5448)],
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
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Row(
                                    children: [
                                      for (final (i, value) in values.indexed)
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.only(
                                              right: 5,
                                            ),
                                            child: Column(
                                              children: [
                                                _SplitFlap(
                                                  value: value,
                                                  gold: i == 3,
                                                  reduceMotion: reduceMotion,
                                                ),
                                                const SizedBox(height: 4),
                                                FittedBox(
                                                  child: Text(
                                                    units[i],
                                                    style: const TextStyle(
                                                      color: _cream,
                                                      fontFamily: 'Ginata Sans',
                                                      fontWeight:
                                                          FontWeight.w600,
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
                                  if (!reduceMotion)
                                    Positioned(
                                      top: -7,
                                      left: 0,
                                      right: 5,
                                      height: 14,
                                      child: IgnorePointer(
                                        child: TweenAnimationBuilder<double>(
                                          key: ValueKey(_gift),
                                          duration: const Duration(
                                            milliseconds: 3800,
                                          ),
                                          tween: Tween(begin: 0, end: 1),
                                          builder: (_, t, _) => CustomPaint(
                                            painter: _GoldTrail(t),
                                          ),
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
    ));
  }
}

class _SplitFlap extends StatefulWidget {
  const _SplitFlap({
    required this.value,
    required this.gold,
    required this.reduceMotion,
  });
  final int value;
  final bool gold;
  final bool reduceMotion;

  @override
  State<_SplitFlap> createState() => _SplitFlapState();
}

class _SplitFlapState extends State<_SplitFlap> {
  int? _previous;

  @override
  void didUpdateWidget(_SplitFlap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion) {
      _previous = null;
    } else if (oldWidget.value != widget.value) {
      _previous = oldWidget.value;
    }
  }

  Widget _face(int value) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: widget.gold
            ? const [Color(0xffffecb9), Color(0xffffcc78)]
            : const [Color(0xff21554b), Color(0xff062823)],
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      child: FittedBox(
        fit: BoxFit.contain,
        child: Text(
          value.toString().padLeft(2, '0'),
          style: TextStyle(
            color: widget.gold
                ? const Color(0xff08342f)
                : const Color(0xffffecc1),
            fontFamily: 'Ginata Sans',
            fontSize: 28,
            height: 1.1,
            fontWeight: FontWeight.bold,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    ),
  );

  Widget _half(int value, bool top) =>
      ClipRect(clipper: _HalfClipper(top), child: _face(value));

  Widget _turn(double t) {
    final old = _previous;
    if (old == null || t >= 1) return _face(widget.value);
    // The old upper flap swings down, exposing the new number on its reverse.
    final front = t < .5;
    final angle = (front ? -t : 1 - t) * math.pi;
    return Stack(
      fit: StackFit.expand,
      children: [
        _half(widget.value, true),
        _half(old, false),
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, -.003)
            ..rotateX(angle),
          child: _half(front ? old : widget.value, front),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 1.1,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: widget.gold ? _gold : const Color(0x6690beaa),
          ),
          color: const Color(0xff062823),
          boxShadow: const [
            BoxShadow(
              color: Color(0x44011a18),
              blurRadius: 5,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_previous == null)
              _face(widget.value)
            else
              TweenAnimationBuilder<double>(
                key: ValueKey(widget.value),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 360),
                curve: Curves.easeInOutCubic,
                builder: (_, t, _) => _turn(t),
              ),
            const Center(
              child: SizedBox(
                height: 1,
                width: double.infinity,
                child: ColoredBox(color: Color(0x77031916)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HalfClipper extends CustomClipper<Rect> {
  const _HalfClipper(this.top);
  final bool top;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, top ? 0 : size.height / 2, size.width, size.height / 2);
  @override
  bool shouldReclip(_HalfClipper oldClipper) => top != oldClipper.top;
}

class _GoldTrail extends CustomPainter {
  const _GoldTrail(this.phase);
  final double phase;
  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(phase);
    if (phase == 0 || phase == 1) return;
    final opacity = math.sin(phase * math.pi);
    final end = Offset(size.width * t, size.height / 2);
    final start = end.translate(-size.width * .24, 0);
    final paint = Paint()
      ..shader = ui.Gradient.linear(start, end, [
        Colors.transparent,
        _gold.withValues(alpha: opacity),
      ]);
    canvas.drawLine(
      Offset(math.max(0, start.dx), start.dy),
      end,
      paint..strokeWidth = 1.2,
    );
    paint
      ..shader = null
      ..color = _gold.withValues(alpha: opacity * .8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(end, 5, paint);
    paint
      ..maskFilter = null
      ..color = _cream.withValues(alpha: opacity);
    canvas.translate(end.dx, end.dy);
    canvas.rotate(phase * math.pi);
    canvas.drawPath(
      Path()
        ..moveTo(0, -7)
        ..quadraticBezierTo(1, -1, 5, 0)
        ..quadraticBezierTo(1, 1, 0, 7)
        ..quadraticBezierTo(-1, 1, -5, 0)
        ..quadraticBezierTo(-1, -1, 0, -7),
      paint,
    );
  }

  @override
  bool shouldRepaint(_GoldTrail old) => old.phase != phase;
}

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
    const red = Color(0xffbd2445);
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
