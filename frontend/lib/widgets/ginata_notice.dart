import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/notification_center.dart';

enum NoticeStyle {
  forest(
    'Forest Mist',
    'Soft lift',
    0xff064039,
    0xff116756,
    0xff8ffed8,
    Icons.forest_rounded,
  ),
  aurora(
    'Aurora',
    'Ribbon sweep',
    0xff342369,
    0xff12536b,
    0xff91f7ff,
    Icons.auto_awesome_rounded,
  ),
  pearl(
    'Pearl',
    'Bubble drift',
    0xffffffff,
    0xffd3edf9,
    0xff4b879a,
    Icons.bubble_chart_rounded,
  ),
  thunder(
    'Thunder',
    'Electric trace',
    0xff162344,
    0xff303475,
    0xffb8b2ff,
    Icons.bolt_rounded,
  ),
  dawn(
    'Daybreak',
    'Sunrise',
    0xffffd8b2,
    0xfffff6ce,
    0xffbd6730,
    Icons.wb_sunny_rounded,
  ),
  moon(
    'Eclipse',
    'Orbit',
    0xff111214,
    0xff363842,
    0xffdedfec,
    Icons.nights_stay_rounded,
  ),
  rose(
    'Petal',
    'Bloom',
    0xff69234a,
    0xff913652,
    0xffffb8cc,
    Icons.local_florist_rounded,
  ),
  pixel(
    'Signal',
    'Pixel ripple',
    0xff023c46,
    0xff17264b,
    0xff3ffff4,
    Icons.graphic_eq_rounded,
  ),
  tide(
    'Lagoon',
    'Rolling wave',
    0xff005572,
    0xff006461,
    0xff69fff6,
    Icons.waves_rounded,
  ),
  ember(
    'Firefly',
    'Rising sparks',
    0xff442031,
    0xff74341a,
    0xffffc373,
    Icons.flare_rounded,
  );

  const NoticeStyle(
    this.label,
    this.motion,
    this.start,
    this.end,
    this.light,
    this.icon,
  );
  final String label, motion;
  final int start, end, light;
  final IconData icon;
  Color get ink =>
      this == pearl || this == dawn ? const Color(0xff192937) : Colors.white;
  Color get glow => Color(light);
}

class NoticePreference {
  static const key = 'ginata_notice_style';
  static final current = ValueNotifier<NoticeStyle>(NoticeStyle.forest);
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(key);
      current.value = NoticeStyle.values.firstWhere(
        (s) => s.name == saved,
        orElse: () => NoticeStyle.forest,
      );
    } on Exception {
      /* Keep the default if storage isn't available. */
    }
  }

  static Future<void> save(NoticeStyle choice) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(key, choice.name)) {
      throw StateError('Storage unavailable');
    }
    current.value = choice;
  }
}

/// Shared by the foreground alert and the sample in Settings.
class GinataNotice extends StatelessWidget {
  const GinataNotice({
    super.key,
    required this.notification,
    required this.onOpen,
    required this.onDismiss,
    this.preview,
  });
  final HostNotification notification;
  final VoidCallback onOpen, onDismiss;
  final NoticeStyle? preview;

  @override
  Widget build(BuildContext context) {
    final style = preview ?? NoticePreference.current.value;
    final compact = MediaQuery.sizeOf(context).height < 480;
    final quiet =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final alert = Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 16 : 24, 16, 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Dismissible(
          key: ValueKey(notification.id),
          onDismissed: (_) => onDismiss(),
          resizeDuration: null,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: quiet ? 1 : 0, end: 1),
            duration: quiet
                ? Duration.zero
                : const Duration(milliseconds: 3300),
            builder: (_, t, child) {
              final entrance = Curves.easeOutCubic.transform(
                (t * 6).clamp(0.0, 1.0),
              );
              final swell = math.sin(t * math.pi);
              final phase = t * math.pi * 2;
              final sideways = switch (style) {
                NoticeStyle.aurora ||
                NoticeStyle.tide => 5 * math.sin(phase) * swell,
                NoticeStyle.pixel => t < .16 ? 3 * math.sin(phase * 14) : 0.0,
                NoticeStyle.thunder => -14 * (1 - entrance),
                _ => 0.0,
              };
              return Transform.translate(
                offset: Offset(
                  sideways,
                  -14 * (1 - entrance) + math.sin(phase * 2) * swell * 2,
                ),
                child: Opacity(
                  opacity: entrance,
                  child: CustomPaint(
                    painter: CloudPainter(style, t, compact: compact),
                    child: child,
                  ),
                ),
              );
            },
            child: Material(
              color: Colors.transparent,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      liveRegion: preview == null,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(32),
                        onTap: onOpen,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            14,
                            compact ? 7 : 11,
                            0,
                            compact ? 7 : 11,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: Color(0xfff2faf6),
                                  shape: BoxShape.circle,
                                ),
                                child: Image.asset(
                                  'assets/images/brand_mark.png',
                                  cacheWidth: 88,
                                  excludeFromSemantics: true,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      notification.title,
                                      maxLines: compact ? 1 : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        height: 1.25,
                                        fontWeight: FontWeight.w700,
                                        color: style.ink,
                                      ),
                                    ),
                                    if (notification.body.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        notification.body,
                                        maxLines: compact ? 1 : 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.3,
                                          color: style.ink.withValues(
                                            alpha: .96,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss notification',
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                      visualDensity: VisualDensity.standard,
                    ),
                    onPressed: onDismiss,
                    color: style.ink,
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return preview != null
        ? alert
        : SafeArea(
            child: Align(alignment: Alignment.topCenter, child: alert),
          );
  }
}

class CloudPainter extends CustomPainter {
  const CloudPainter(this.style, this.t, {this.compact = false});
  final NoticeStyle style;
  final double t;
  final bool compact;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final phase = t * 2 * math.pi;
    final pulse = math.sin(t * math.pi);
    final crest = (compact ? 10.0 : 16.0) * (1 + .12 * math.sin(phase * 2));
    final count = w < 110 ? 3 : [4, 3, 6, 4, 3, 5, 5, 7, 4, 6][style.index];
    final left = math.min(24.0, w * .14);
    final step = (w - left * 2) / count;
    final path = Path()..moveTo(left, 3);
    for (int i = 0; i < count; i++) {
      final x = left + i * step;
      final lift =
          crest *
              (.65 +
                  .25 * math.sin(i * 2 + style.index) +
                  .2 * math.sin(phase * 2 + i)) +
          (i == count ~/ 2 ? 5 : 0);
      path.cubicTo(x + step * .18, -lift, x + step * .8, -lift, x + step, 3);
    }
    path.cubicTo(w + 6, 0, w + 10, h - 3, w - left, h - 2);
    for (int i = 0; i < count; i++) {
      final x = w - left - i * step;
      final lift = (w < 110 ? 4 : 7) + 3 * math.sin(phase * 2 + i);
      path.cubicTo(
        x - step * .18,
        h + lift,
        x - step * .8,
        h + lift,
        x - step,
        h - 2,
      );
    }
    path
      ..cubicTo(-9, h + 1, -7, 0, left, 3)
      ..close();
    final light = style.glow;
    canvas.drawPath(
      path,
      Paint()
        ..color = light.withValues(alpha: .30 + .19 * pulse)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1, -.7 * math.cos(phase)),
          end: Alignment.centerRight,
          colors: [Color(style.start), Color(style.end)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = light.withValues(alpha: .85),
    );
    if (w < 110) return;
    final ink = Paint()
      ..color = light
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    // Keep motion at the rim so the text stays still.
    final anchor = Offset(w * .78, 0);
    switch (style) {
      case NoticeStyle.forest:
      case NoticeStyle.pearl:
        for (int i = 0; i < (style == NoticeStyle.pearl ? 7 : 3); i++) {
          final f = (t + i * .37) % 1;
          ink
            ..style = style == NoticeStyle.pearl
                ? PaintingStyle.stroke
                : PaintingStyle.fill
            ..color = light.withValues(
              alpha: .45 + .48 * math.sin(f * math.pi),
            );
          canvas.drawCircle(
            Offset(
              w * (.15 + i * .105) + 4 * math.sin(phase + i),
              h + 7 + f * 7,
            ),
            2 + 2 * math.sin(f * math.pi),
            ink,
          );
        }
      case NoticeStyle.aurora:
      case NoticeStyle.tide:
        for (int j = 0; j < 2; j++) {
          final trail = Path();
          for (int n = 0; n <= 48; n++) {
            final x = w * (.08 + .84 * n / 48);
            final y = h + 4 + 3 * j + 3 * math.sin(n * .24 + phase * 2 + j);
            if (n == 0) {
              trail.moveTo(x, y);
            } else {
              trail.lineTo(x, y);
            }
          }
          canvas.drawPath(
            trail,
            ink
              ..style = PaintingStyle.stroke
              ..color = (j == 0 ? light : const Color(0xffae92ff)).withValues(
                alpha: .75,
              ),
          );
        }
        if (style == NoticeStyle.aurora) {
          canvas.save();
          canvas.clipPath(path);
          canvas.drawRect(
            Offset.zero & size,
            Paint()
              ..shader = LinearGradient(
                colors: [
                  Colors.transparent,
                  light.withValues(alpha: .12),
                  Colors.transparent,
                ],
              ).createShader(Rect.fromLTWH(w * (t * 1.7 - .7), 0, w * .7, h)),
          );
          canvas.restore();
        }
      case NoticeStyle.thunder:
        final x = w * (.26 + .5 * t);
        canvas.drawPath(
          Path()
            ..moveTo(x - 17, -4)
            ..lineTo(x - 3, -9)
            ..lineTo(x - 7, 0)
            ..lineTo(x + 13, -8),
          ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.3,
        );
      case NoticeStyle.dawn:
        final center = anchor.translate(0, -3 - 5 * pulse);
        canvas.drawCircle(center, 6, ink);
        for (int i = 0; i < 7; i++) {
          final v = Offset.fromDirection(math.pi + i * math.pi / 6, 1);
          canvas.drawLine(center + v * 8, center + v * (10 + 2 * pulse), ink);
        }
      case NoticeStyle.moon:
        canvas.drawCircle(anchor.translate(0, -5), 7, ink);
        canvas.drawCircle(
          anchor.translate(3 + 2 * pulse, -7),
          6,
          Paint()..color = Color(style.end),
        );
        canvas.drawCircle(
          anchor.translate(14 * math.cos(phase), -6 + 7 * math.sin(phase)),
          2,
          ink,
        );
      case NoticeStyle.rose:
        for (int i = 0; i < 5; i++) {
          canvas.drawCircle(
            anchor.translate(0, -4) +
                Offset.fromDirection(i * math.pi * .4 + phase, 5 + 2 * pulse),
            3,
            ink,
          );
        }
        canvas.drawCircle(
          anchor.translate(0, -4),
          2,
          Paint()..color = Colors.white,
        );
      case NoticeStyle.pixel:
        for (int i = 0; i < 12; i++) {
          canvas.drawRect(
            Rect.fromLTWH(
              w * .36 + 6 * i,
              h - 2,
              3,
              6 + 7 * (1 + math.sin(phase * 3 + i * .75)) * .5,
            ),
            ink,
          );
        }
      case NoticeStyle.ember:
        for (int i = 0; i < 10; i++) {
          final f = (t + i * .37) % 1;
          canvas.drawCircle(
            Offset(w * (.15 + i * .075) + 5 * math.sin(phase + i), 3 - 19 * f),
            1.7,
            ink..color = light.withValues(alpha: math.sin(math.pi * f)),
          );
        }
    }
  }

  @override
  bool shouldRepaint(CloudPainter old) =>
      old.t != t || old.style != style || old.compact != compact;
}
