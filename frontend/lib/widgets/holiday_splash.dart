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
    with TickerProviderStateMixin {
  static const _gold = Color(0xffffda90);
  late final _start = widget.now().toUtc();
  late final _newYear = !_start.isBefore(DateTime.utc(2026, 12, 31, 21));
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  );
  late final _journey = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
    value: 1,
  );
  void _stir() {
    if (_show && !_opening) _shake.forward(from: 0);
  }

  late final _pull = AnimationController(vsync: this);
  late final _spring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  bool _opening = false;
  bool _settling = false;
  double _threshold = 96;
  Offset _drag = Offset.zero;
  Offset _returnFrom = Offset.zero;

  Offset get _stretch => _settling
      ? _returnFrom * (1 - Curves.elasticOut.transform(_spring.value))
      : _drag;

  void _release({bool cancel = false}) {
    if (_opening || !_show) return;
    if (!cancel && _stretch.distance >= _threshold) {
      _opening = true;
      _animation.stop();
      _journey.stop();
      _shake.stop();
      _pull
          .animateTo(
            1,
            duration: const Duration(milliseconds: 310),
            curve: Curves.easeInCubic,
          )
          .then((_) => _finish());
    } else {
      _returnFrom = _stretch;
      _settling = true;
      _spring.forward(from: 0).then((_) {
        if (!mounted || !_show) return;
        setState(() {
          _drag = Offset.zero;
          _settling = false;
        });
      });
    }
  }

  bool _checked = false;
  bool _started = false;
  bool _show = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_show) {
        _animation.stop();
        _journey.stop();
        _shake.stop();
        _pull.stop();
        _spring.stop();
      }
      _show = false;
    } else if (!_checked &&
        !_start.isBefore(DateTime.utc(2026, 11, 30, 21)) &&
        _start.isBefore(DateTime.utc(2027, 1, 7, 21))) {
      _show = true;
      _started = true;
      _journey.repeat();
      _animation.forward();
    }
    _checked = true;
  }

  void _finish() {
    if (!mounted || !_show) return;
    _animation.stop();
    _journey.stop();
    _shake.stop();
    _pull.stop();
    _spring.stop();
    setState(() => _show = false);
  }

  @override
  void dispose() {
    if (_started) {
      _animation.dispose();
      _journey.dispose();
      _shake.dispose();
      _pull.dispose();
      _spring.dispose();
    }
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
          Listener(
            behavior: HitTestBehavior.opaque,
            child: AnimatedBuilder(
              animation: Listenable.merge([
                _animation,
                _pull,
                _spring,
                _journey,
                _shake,
              ]),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Ginata',
                    style: TextStyle(
                      fontFamily: 'Ginata Serif',
                      fontSize: 68,
                      height: 1.04,
                      color: Color(0xfffff8e5),
                      letterSpacing: -2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _newYear ? 'Happy New Year, 2027!' : 'Merry Christmas!',
                    style: const TextStyle(
                      fontFamily: 'Ginata Serif',
                      fontSize: 26,
                      height: 1.2,
                      color: _gold,
                    ),
                  ),
                ],
              ),
              builder: (context, wordmark) {
                final t = _animation.value;
                final reveal = const Interval(
                  .16,
                  .46,
                  curve: Curves.easeOutCubic,
                ).transform(t);
                final drag = _stretch;
                final ready = drag.distance >= _threshold;
                final phase = _journey.value * 2 * math.pi;
                final compact = MediaQuery.sizeOf(context).height < 520;
                final idle = drag == Offset.zero && !_settling;
                final restingY = compact ? 59.0 : 94.0;
                final cordHeight = restingY + 34;
                final bottomGap = compact ? 54.0 : 82.0;
                final reach = math.min(drag.distance, _threshold + 22);
                final delta = idle
                    ? Offset(6 * math.sin(phase * 2), 0)
                    : drag.distance == 0
                    ? Offset.zero
                    : drag * (reach / drag.distance);
                final handle = Offset(139, restingY) + delta;
                return BlockSemantics(
                  child: Material(
                    type: MaterialType.transparency,
                    child: Opacity(
                      opacity: 1,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: 1 - _pull.value,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(0, -.32),
                                  radius: .96,
                                  colors: [
                                    Color(0xff185d4b),
                                    Color(0xff07332e),
                                    Color(0xff041f23),
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    blurRadius: 24,
                                    color: Colors.black54,
                                  ),
                                ],
                              ),
                              child: SafeArea(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    CustomPaint(painter: _StarryNight(t)),
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        14,
                                        compact ? 12 : 35,
                                        14,
                                        bottomGap + cordHeight - 3,
                                      ),
                                      child: Align(
                                        alignment: Alignment.bottomCenter,
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 244,
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Opacity(
                                                  opacity: reveal,
                                                  child: wordmark,
                                                ),
                                                const SizedBox(height: 18),
                                                SizedBox(
                                                  width: 308,
                                                  height: 322,
                                                  child: Stack(
                                                    alignment:
                                                        Alignment.topCenter,
                                                    children: [
                                                      Semantics(
                                                        button: true,
                                                        label:
                                                            'Shake the snow globe',
                                                        child: GestureDetector(
                                                          key: const ValueKey(
                                                            'holiday-globe',
                                                          ),
                                                          onTap: _stir,
                                                          child: Transform.rotate(
                                                            alignment:
                                                                const Alignment(
                                                                  0,
                                                                  .9,
                                                                ),
                                                            angle:
                                                                math.sin(
                                                                  _shake.value *
                                                                      math.pi *
                                                                      16,
                                                                ) *
                                                                .083 *
                                                                math.pow(
                                                                  1 -
                                                                      _shake
                                                                          .value,
                                                                  5,
                                                                ),
                                                            child: Container(
                                                              width: 300,
                                                              height: 300,
                                                              decoration: BoxDecoration(
                                                                shape: BoxShape
                                                                    .circle,
                                                                border: Border.all(
                                                                  color: const Color(
                                                                    0xfff7efcc,
                                                                  ),
                                                                  width: 2,
                                                                ),
                                                                boxShadow: const [
                                                                  BoxShadow(
                                                                    color: Color(
                                                                      0x6698efda,
                                                                    ),
                                                                    blurRadius:
                                                                        38,
                                                                  ),
                                                                ],
                                                              ),
                                                              child: ClipOval(
                                                                child: CustomPaint(
                                                                  foregroundPainter:
                                                                      _Crystal(
                                                                        _shake
                                                                            .value,
                                                                        phase,
                                                                      ),
                                                                  child: Transform.scale(
                                                                    scale:
                                                                        1 +
                                                                        .17 *
                                                                            (1 -
                                                                                math.cos(phase)),
                                                                    alignment:
                                                                        const Alignment(
                                                                          0,
                                                                          .35,
                                                                        ),
                                                                    child: Image.asset(
                                                                      'assets/images/holiday_lodge.webp',
                                                                      fit: BoxFit
                                                                          .cover,
                                                                      errorBuilder:
                                                                          (
                                                                            _,
                                                                            _,
                                                                            _,
                                                                          ) => CustomPaint(
                                                                            painter: _ChristmasTree(
                                                                              t,
                                                                            ),
                                                                          ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      Positioned(
                                                        bottom: 0,
                                                        child: Container(
                                                          width: 228,
                                                          height: 46,
                                                          alignment:
                                                              Alignment.center,
                                                          decoration: BoxDecoration(
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  17,
                                                                ),
                                                            gradient:
                                                                const LinearGradient(
                                                                  colors: [
                                                                    Color(
                                                                      0xff855625,
                                                                    ),
                                                                    Color(
                                                                      0xffffe5aa,
                                                                    ),
                                                                    Color(
                                                                      0xffbc8332,
                                                                    ),
                                                                    Color(
                                                                      0xffffde8c,
                                                                    ),
                                                                    Color(
                                                                      0xff865622,
                                                                    ),
                                                                  ],
                                                                ),
                                                          ),
                                                          child: Container(
                                                            width: 228,
                                                            height: 34,
                                                            alignment: Alignment
                                                                .center,
                                                            decoration: BoxDecoration(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    12,
                                                                  ),
                                                              color:
                                                                  const Color(
                                                                    0xff093a32,
                                                                  ),
                                                            ),
                                                            child: const Icon(
                                                              Icons
                                                                  .auto_awesome_rounded,
                                                              color: _gold,
                                                              size: 23,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          right: 18,
                                          top: 12,
                                        ),
                                        child: TextButton(
                                          onPressed: _finish,
                                          style: TextButton.styleFrom(
                                            foregroundColor: _gold,
                                          ),
                                          child: const Text('Skip'),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          // A fixed-size touch target stays usable even when the lodge scales down.
                          if (!_opening)
                            SafeArea(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: bottomGap),
                                  child: SizedBox(
                                    width: 278,
                                    height: cordHeight,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Positioned.fill(
                                          child: CustomPaint(
                                            painter: _Silk(ready, handle),
                                          ),
                                        ),
                                        Positioned(
                                          left: handle.dx - 31,
                                          top: handle.dy - 31,
                                          child: Semantics(
                                            button: true,
                                            label:
                                                'Tug the gold star to open Ginata',
                                            onTap: _finish,
                                            child: GestureDetector(
                                              key: const ValueKey(
                                                'holiday-grip',
                                              ),
                                              behavior: HitTestBehavior.opaque,
                                              onPanStart: (_) {
                                                final current = _stretch;
                                                _spring.stop();
                                                setState(() {
                                                  _drag = current;
                                                  _settling = false;
                                                  _threshold = compact
                                                      ? 42
                                                      : 65;
                                                });
                                              },
                                              onPanUpdate: (details) {
                                                if (!_opening) {
                                                  if (_drag.distance <
                                                          _threshold &&
                                                      (_drag + details.delta)
                                                              .distance >=
                                                          _threshold) {
                                                    _stir();
                                                  }
                                                  setState(
                                                    () =>
                                                        _drag += details.delta,
                                                  );
                                                }
                                              },
                                              onPanEnd: (_) => _release(),
                                              onPanCancel: () =>
                                                  _release(cancel: true),
                                              child: const SizedBox.square(
                                                dimension: 62,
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

                          if (!_opening)
                            SafeArea(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    24,
                                    0,
                                    24,
                                    compact ? 6 : 28,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: const Color(0xef052823),
                                        borderRadius: BorderRadius.circular(32),
                                        border: Border.all(
                                          color: ready
                                              ? _gold
                                              : const Color(0x55ffda90),
                                        ),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 11,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              ready
                                                  ? 'Release to open'
                                                  : 'Tug the gold star',
                                              style: const TextStyle(
                                                fontFamily: 'Ginata Sans',
                                                color: Color(0xfffff7e2),
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Transform.translate(
                                              offset: Offset(
                                                0,
                                                ready
                                                    ? 0
                                                    : 3 * math.sin(t * 24),
                                              ),
                                              child: Icon(
                                                ready
                                                    ? Icons.check_rounded
                                                    : Icons
                                                          .keyboard_arrow_down_rounded,
                                                color: _gold,
                                                size: 22,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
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
              },
            ),
          ),
      ],
    );
  }
}

class _Crystal extends CustomPainter {
  const _Crystal(this.progress, this.phase);
  final double progress, phase;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xdcfffbec);
    for (int i = 0; i < 62; i++) {
      final drift = phase * (i % 3 + 1);
      final base = ((i * 47 % 109) / 109 + drift / (2 * math.pi)) % 1;
      final swirl = math.sin(math.pi * progress);
      final lift =
          math.sin(math.pi * math.sqrt(progress)) * (.2 + .55 * (i % 9) / 9);
      final x =
          .5 +
          .46 * math.sin(i * 31.0) +
          .09 * math.sin(i + drift + progress * 9) * swirl;
      final y = (base - lift + 1) % 1;
      canvas.drawCircle(
        Offset(x * size.width, y * size.height),
        1 + (i % 4) * .35 + swirl,
        paint,
      );
    }
    final bounds = Offset.zero & size;
    canvas.drawOval(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.transparent, Color(0x18c2ffff), Color(0xafe7fffc)],
          stops: [.73, .9, 1],
        ).createShader(bounds),
    );
    canvas.drawArc(
      bounds.deflate(16),
      -2.75,
      .72,
      false,
      Paint()
        ..color = const Color(0xccffffff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Crystal old) =>
      old.progress != progress || old.phase != phase;
}

// The silk rope bends in both axes and its brass handle follows the finger.
class _Silk extends CustomPainter {
  const _Silk(this.ready, this.center);
  final bool ready;
  final Offset center;
  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(size.width / 2, 0);
    canvas.drawCircle(start, 7, Paint()..color = const Color(0xffffd48b));
    final end = center - const Offset(0, 23);
    final bend = end - start;
    final cord = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        start.dx + bend.dx * .2,
        start.dy + bend.dy * .28,
        start.dx + bend.dx * .82,
        start.dy + bend.dy * .66,
        end.dx,
        end.dy,
      );
    canvas.drawPath(
      cord.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0xaa001614)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 16
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      cord,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0xff6b1231),
            Color(0xffe84a55),
            Color(0xffb61f38),
            Color(0xfffdaf91),
          ],
        ).createShader(Rect.fromCenter(center: end, width: 70, height: 170))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
    final highlight = Paint()
      ..color = const Color(0xefffe29b)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    for (final metric in cord.computeMetrics()) {
      for (double p = 2; p < metric.length; p += 8) {
        canvas.drawPath(
          metric.extractPath(p, math.min(p + 3, metric.length)),
          highlight,
        );
      }
    }

    if (ready) {
      canvas.drawCircle(
        center,
        30,
        Paint()
          ..color = const Color(0x70ffdd91)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
    }
    canvas.drawCircle(center, 22, Paint()..color = const Color(0xff08312c));
    final gold = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xffb47728),
          Color(0xffffe4a0),
          Color(0xfffffff3),
          Color(0xffb47728),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: 24))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawCircle(center, 21, gold);
    canvas.drawCircle(center, 25, highlight..strokeWidth = 1);
    if (!ready) {
      final diamond = Path()
        ..moveTo(0, -15)
        ..quadraticBezierTo(2, -2, 13, 0)
        ..quadraticBezierTo(2, 2, 0, 15)
        ..quadraticBezierTo(-2, 2, -13, 0)
        ..quadraticBezierTo(-2, -2, 0, -15);
      canvas.drawPath(diamond.shift(center), gold..style = PaintingStyle.fill);
      return;
    }
    final mark = Path()
      ..moveTo(center.dx - 7, center.dy - 2)
      ..lineTo(center.dx - 2, center.dy + 5)
      ..lineTo(center.dx + 8, center.dy - 8);
    canvas.drawPath(mark, highlight..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(_Silk old) => old.ready != ready || old.center != center;
}

class _StarryNight extends CustomPainter {
  const _StarryNight(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final w = size.width, h = size.height;
    for (var layer = 0; layer < 3; layer++) {
      final near = layer == 2;
      final color = const [
        Color(0xff28615c),
        Color(0xff113f3b),
        Color(0xff082d2d),
      ][layer];
      double base(double x) =>
          h *
          (.78 + layer * .077 + .055 * math.sin(4 * x / w + layer * .9 - .45));
      final hill = Path()..moveTo(0, h);
      for (var x = 0.0; x <= w + 4; x += 4) {
        hill.lineTo(x, base(x));
      }
      hill.lineTo(w, h);
      canvas.drawPath(hill, paint..color = color);
      final step = 16.0 + layer * 14;
      for (var i = -1; i < w / step + 2; i++) {
        final x = i * step + t * (8 + layer * 9);
        if ((x - w / 2).abs() < w * .19) continue;
        final height =
            step * (1.2 + 2 * (i * .61 % 1)) * (.36 + 1.5 * (x / w - .5).abs());
        canvas.save();
        canvas.translate(x, base(x) + 6);
        canvas.scale(height / 100);
        for (var j = 0; j < 3; j++) {
          final r = 16.0 + j * 5, y = -100.0 + j * 25;
          canvas.drawPath(
            Path()
              ..moveTo(0, y)
              ..lineTo(r, y + 50)
              ..lineTo(-r, y + 50)
              ..close(),
            paint..color = color,
          );
          canvas.drawPath(
            Path()
              ..moveTo(0, y)
              ..lineTo(r * .65, y + 33)
              ..lineTo(0, y + 24)
              ..lineTo(-r * .65, y + 33)
              ..close(),
            paint
              ..color = near
                  ? const Color(0xff92bfb4)
                  : const Color(0xff73a79e),
          );
        }
        canvas.restore();
      }
    }
    final border = Paint()
      ..color = const Color(0x88ffda90)
      ..strokeWidth = .9
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(
      RRect.fromLTRBR(10, 10, w - 10, h - 10, const Radius.circular(24)),
      border,
    );
    for (final top in [true, false]) {
      for (final left in [true, false]) {
        canvas.save();
        canvas.translate(left ? 16 : w - 16, top ? 16 : h - 16);
        canvas.scale(left ? 1 : -1, top ? 1 : -1);
        canvas.drawPath(
          Path()
            ..moveTo(62, 0)
            ..lineTo(27, 0)
            ..quadraticBezierTo(26, 26, 0, 27)
            ..lineTo(0, 62),
          border,
        );
        canvas.drawCircle(
          const Offset(8, 8),
          2,
          paint..color = const Color(0xffffda90),
        );
        canvas.restore();
      }
    }
    for (var i = 1; i <= 22; i++) {
      final x = w * (i * .3231 % 1);
      final y = h * (i * .75487 % 1);
      if ((x - w / 2).abs() < 110 && y > h * .2) continue;
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(.52 + .3 * math.sin(16 * t + i));
      final star = Path()
        ..moveTo(0, -10)
        ..quadraticBezierTo(1, -1, 7, 0)
        ..quadraticBezierTo(1, 1, 0, 10)
        ..quadraticBezierTo(-1, 1, -7, 0)
        ..quadraticBezierTo(-1, -1, 0, -10);
      canvas.drawPath(star, paint..color = const Color(0xffffdc88));
      canvas.restore();
    }
    for (var i = 1; i <= 100; i++) {
      final p = Offset(
        size.width * (i * .618 % 1) + math.sin(t * 5 + i) * 11,
        (size.height * (i * .413 % 1) + t * (55 + i % 3 * 48)) % size.height,
      );
      if ((p.dx - size.width / 2).abs() < 125 &&
          (p.dy - size.height / 2).abs() < 185) {
        continue;
      }
      paint.color = const Color(
        0xfffffaea,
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
    canvas.translate(size.width / 2, 34);
    // The crescent of golden boughs grows from the base.
    final growth = const Interval(
      .03,
      .42,
      curve: Curves.easeOutCubic,
    ).transform(t);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      canvas.translate(0, 88);
      const radius = 122.0;
      final stem = Paint()
        ..color = gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        1.45,
        -growth * 2.78,
        false,
        stem,
      );
      for (var i = 0; i < 21 * growth; i++) {
        canvas.save();
        canvas.rotate(1.45 - i * .132);
        canvas.translate(radius, 0);
        canvas.scale(math.min(1, 21 * growth - i));
        if (i % 4 == 0) {
          canvas.drawCircle(Offset.zero, 3.5, paint..color = red);
          canvas.drawCircle(const Offset(5, -3), 2.5, paint);
        } else {
          for (final d in [-1.0, 1.0]) {
            canvas.save();
            canvas.rotate(d * .62);
            canvas.drawOval(
              const Rect.fromLTWH(-2.8, -15, 5.6, 15),
              paint..color = i % 3 == 0 ? gold : const Color(0xff8dc39a),
            );
            canvas.restore();
          }
        }
        canvas.restore();
      }
      canvas.restore();
    }
    void dot(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = color);
    for (var i = 0; i < 3; i++) {
      canvas.save();
      canvas.translate(0, 179 - i * 43);
      canvas.scale(
        Interval(
          i * .05,
          .23 + i * .05,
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
      canvas.drawPath(
        Path()
          ..moveTo(-w * .72, -25)
          ..quadraticBezierTo(0, -7, w * .72, -25),
        Paint()
          ..color = gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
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
    // A comet arcs into the treetop, leaving a trail of golden sparks.
    for (var i = 32; i >= 0; i--) {
      final u = const Interval(
        0,
        .36,
        curve: Curves.easeInOut,
      ).transform((t - i * .004).clamp(0.0, 1.0));
      final p = Offset(
        135 * math.sin(2 * math.pi * u) * (1 - u),
        178 - 158 * u,
      );
      final intensity =
          (1 - i / 34) * (1 - const Interval(.36, .53).transform(t));
      dot(p.dx, p.dy, 4 * (1 - i / 34), gold.withValues(alpha: intensity));
    }
    canvas.save();
    canvas.translate(0, 20);
    canvas.scale(
      const Interval(.32, .48, curve: Curves.easeOutBack).transform(t),
    );
    final glow = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xb6ffda90), Color(0x00ffda90)],
      ).createShader(const Rect.fromLTWH(-65, -65, 130, 130));
    canvas.drawCircle(Offset.zero, 65, glow);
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

    for (var i = 0; i < 2; i++) {
      canvas.save();
      canvas.translate(-68 + i * 35.0, 190);
      canvas.scale(
        Interval(
              .44 + i * .05,
              .62 + i * .05,
              curve: Curves.easeOutBack,
            ).transform(t) *
            (1 - i * .21),
      );
      canvas.drawRRect(
        RRect.fromLTRBR(-19, -35, 19, 0, const Radius.circular(4)),
        paint..color = i == 0 ? red : gold,
      );
      final ribbon = i == 0 ? gold : red;
      canvas.drawRect(
        const Rect.fromLTWH(-3, -36, 6, 36),
        paint..color = ribbon,
      );
      canvas.drawRect(const Rect.fromLTWH(-20, -30, 40, 5), paint);
      dot(-5, -38, 5, ribbon);
      dot(5, -38, 5, ribbon);
      canvas.restore();
    }

    // Santa pops out beside the lowest branch.
    canvas.translate(
      62,
      151 +
          25 *
              (1 -
                  const Interval(
                    .29,
                    .51,
                    curve: Curves.easeOutCubic,
                  ).transform(t)),
    );
    canvas.scale(
      const Interval(.29, .51, curve: Curves.easeOutBack).transform(t),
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
