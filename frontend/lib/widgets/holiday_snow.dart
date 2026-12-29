import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/ginata_theme.dart';

/// Paint above the child without intercepting its InkWell or booking action.
class HolidaySnow extends StatefulWidget {
  const HolidaySnow({super.key, required this.child});
  final Widget child;
  @override
  State<HolidaySnow> createState() => _HolidaySnowState();
}

class _HolidaySnowState extends State<HolidaySnow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _snow;
  @override
  void initState() {
    super.initState();
    _snow = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 980),
    );
  }

  Offset? _start;

  @override
  void dispose() {
    _snow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!GinataFinish.of(context).festive) return widget.child;
    final still = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (e) => _start = e.position,
      onPointerCancel: (_) => _start = null,
      onPointerUp: (e) {
        if (!still && _start != null && (e.position - _start!).distance < 12) {
          _snow.forward(from: 0);
        }
        _start = null;
      },
      child: CustomPaint(
        foregroundPainter: _Frost(_snow, still),
        child: widget.child,
      ),
    );
  }
}

class _Frost extends CustomPainter {
  _Frost(this.time, this.still) : super(repaint: time);
  final Animation<double> time;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final t = still ? 0.0 : time.value;
    final w = size.width;
    final paint = Paint();
    final cap = Path()
      ..moveTo(w * .12, 2)
      ..quadraticBezierTo(w * .2, -3, w * .32, 0)
      ..quadraticBezierTo(w * .43, -4, w * .59, 0)
      ..quadraticBezierTo(w * .68, -2, w * .85, 2)
      ..quadraticBezierTo(w * .7, 3, w * .55, 2)
      ..quadraticBezierTo(w * .46, 5, w * .38, 2)
      ..close();
    if (t == 0 || t > .63) {
      final opacity = t == 0 ? 1.0 : ((t - .63) / .37).clamp(0.0, 1.0);
      canvas.drawPath(
        cap.shift(const Offset(0, 1)),
        paint..color = const Color(0xff91bcc6).withValues(alpha: .8 * opacity),
      );
      canvas.drawPath(
        cap,
        paint..color = Colors.white.withValues(alpha: opacity),
      );
    } else {
      final p = t / .63;
      for (int i = 0; i < 15; i++) {
        final x = w * (.14 + .048 * i) + math.sin(i * 7) * p * 12;
        final y = 2 - 10 * math.sin(p * math.pi) + p * p * (14 + i % 5 * 5);
        canvas.drawCircle(
          Offset(x, y),
          1 + i % 3 * .52,
          paint..color = const Color(0xffdaf5ff).withValues(alpha: 1 - p),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Frost oldDelegate) =>
      oldDelegate.still != still || oldDelegate.time != time;
}
