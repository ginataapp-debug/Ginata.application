import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Only wraps the initial host route. Authentication mounts on the first frame.
class HolidaySplash extends StatefulWidget {
  const HolidaySplash({
    super.key,
    required this.child,
    this.now = DateTime.now,
  });

  final Widget child;
  final DateTime Function() now;

  @override
  State<HolidaySplash> createState() => _HolidaySplashState();
}

class _HolidaySplashState extends State<HolidaySplash>
    with SingleTickerProviderStateMixin {
  static const _gold = Color(0xffffda90);
  late final _start = widget.now().toUtc();
  late final _newYear = !_start.isBefore(DateTime.utc(2026, 12, 31, 21));
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );
  bool _checked = false;
  bool _started = false;
  bool _show = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_show) _animation.stop();
      _show = false;
    } else if (!_checked &&
        !_start.isBefore(DateTime.utc(2026, 11, 30, 21)) &&
        _start.isBefore(DateTime.utc(2027, 1, 7, 21))) {
      _show = true;
      _started = true;
      _animation.forward().then((_) => _finish());
    }
    _checked = true;
  }

  void _finish() {
    if (!mounted || !_show) return;
    _animation.stop();
    setState(() => _show = false);
  }

  @override
  void dispose() {
    if (_started) _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_started) return widget.child;
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (_show)
          AnimatedBuilder(
            animation: _animation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Ginata',
                  style: TextStyle(
                    fontFamily: 'Ginata Serif',
                    fontSize: 64,
                    height: 1.05,
                    color: Color(0xfffff8e5),
                    letterSpacing: -2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _newYear ? 'Happy New Year, 2027!' : 'Merry Christmas!',
                  style: const TextStyle(
                    fontFamily: 'Ginata Sans',
                    fontSize: 20,
                    color: _gold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            builder: (context, wordmark) {
              final t = _animation.value;
              final reveal = const Interval(
                0,
                .4,
                curve: Curves.easeOutCubic,
              ).transform(t);
              return Opacity(
                opacity:
                    1 -
                    const Interval(
                      .81,
                      1,
                      curve: Curves.easeInOut,
                    ).transform(t),
                child: BlockSemantics(
                  child: Material(
                    color: const Color(0xff052b27),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -.24),
                          radius: .83,
                          colors: [Color(0xff176052), Color(0xff042823)],
                        ),
                      ),
                      child: SafeArea(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CustomPaint(painter: _StarryNight(t)),
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 48,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CustomPaint(
                                        size: const Size(220, 198),
                                        painter: _ChristmasTree(t),
                                      ),
                                      const SizedBox(height: 12),
                                      Transform.translate(
                                        offset: Offset(0, 14 * (1 - reveal)),
                                        child: Opacity(
                                          opacity: reveal,
                                          child: wordmark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.topRight,
                              child: TextButton(
                                onPressed: _finish,
                                style: TextButton.styleFrom(
                                  foregroundColor: _gold,
                                ),
                                child: const Text('Skip'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _StarryNight extends CustomPainter {
  const _StarryNight(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 1; i <= 60; i++) {
      final p = Offset(
        size.width * (i * .618 % 1),
        size.height * (i * .413 % 1) - t * 12,
      );
      if ((p.dx - size.width / 2).abs() < 125 &&
          (p.dy - size.height / 2).abs() < 185)
        continue;
      paint.color = const Color(
        0xffffebae,
      ).withValues(alpha: .45 + .33 * math.sin(8 * t + i));
      canvas.drawCircle(p, 1 + i % 3 * .5, paint);
    }
  }

  @override
  bool shouldRepaint(_StarryNight oldDelegate) => oldDelegate.t != t;
}

class _ChristmasTree extends CustomPainter {
  const _ChristmasTree(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const gold = Color(0xffffda90);
    const cream = Color(0xfffff6de);
    const red = Color(0xffe54344);
    final paint = Paint();
    canvas.translate(size.width / 2, 0);
    void dot(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = color);
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(0, 179 - i * 43);
      canvas.scale(
        Interval(
          i * .07,
          .34 + i * .07,
          curve: Curves.easeOutBack,
        ).transform(t),
      );
      final w = 89.0 - i * 20;
      canvas.drawPath(
        Path()
          ..moveTo(0, -83)
          ..quadraticBezierTo(w * .5, -27, w, -9)
          ..quadraticBezierTo(0, 13, -w, -9)
          ..quadraticBezierTo(-w * .5, -27, 0, -83),
        paint
          ..color = const [
            Color(0xff1c8464),
            Color(0xff35a57d),
            Color(0xff6fc79a),
          ][i],
      );
      for (var j = -4; j <= 4; j++) {
        dot(
          w * j * .17,
          -17 - j * j * .46,
          3.3 + math.sin(t * 10 + j),
          j % 3 == 0 ? red : gold,
        );
      }
      canvas.restore();
    }
    canvas.save();
    canvas.translate(0, 20);
    canvas.scale(
      const Interval(.26, .55, curve: Curves.easeOutBack).transform(t),
    );
    canvas.rotate(.15 * math.sin(t * 10));
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final p = Offset.fromDirection(math.pi * (i / 5 - .5), i.isEven ? 21 : 9);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(star..close(), paint..color = gold);
    canvas.restore();

    // Santa pops out beside the lowest branch.
    canvas.translate(
      62,
      151 +
          25 *
              (1 -
                  const Interval(
                    .12,
                    .48,
                    curve: Curves.easeOutCubic,
                  ).transform(t)),
    );
    canvas.scale(
      const Interval(.12, .48, curve: Curves.easeOutBack).transform(t),
    );
    canvas.rotate(.12 * math.sin(t * 9));
    dot(0, 20, 24, red);
    dot(0, 0, 28, cream);
    dot(0, -7, 21, const Color(0xffc2784c));
    canvas.drawPath(
      Path()
        ..moveTo(-26, -20)
        ..quadraticBezierTo(-12, -70, 33, -29)
        ..lineTo(12, -32)
        ..lineTo(25, -20)
        ..close(),
      paint..color = red,
    );
    dot(33, -29, 6, cream);
    canvas.drawRRect(
      RRect.fromLTRBR(-27, -26, 26, -15, const Radius.circular(6)),
      paint..color = cream,
    );
    dot(-9, -7, 2.3, const Color(0xff371c19));
    dot(9, -7, t > .57 && t < .66 ? .7 : 2.3, const Color(0xff371c19));
    dot(0, 9, 6, const Color(0xff71272a));
    dot(-6, 3, 7, Colors.white);
    dot(6, 3, 7, Colors.white);
    dot(0, 0, 4, const Color(0xffffad80));
    dot(0, 34, 3, gold);
    canvas.translate(23, 22);
    canvas.rotate(.32 + .32 * math.sin(t * 19));
    dot(0, -9, 9, cream);
    dot(0, -17, 9, red);
    dot(-8, -15, 4, red);
  }

  @override
  bool shouldRepaint(_ChristmasTree oldDelegate) => oldDelegate.t != t;
}
