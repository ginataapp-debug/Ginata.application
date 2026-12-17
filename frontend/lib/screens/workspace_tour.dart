import 'dart:math' as math;
import '../widgets/ginata_nav_shell.dart' show tourDestination;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';

enum GuideTarget {
  brand,
  homes,
  share,
  calendar,
  stays,
  checkins,
  team,
  invoices,
  finance,
}

typedef _Lesson = (IconData, String, String, String, GuideTarget?);
const _hosts = <_Lesson>[
  (
    Icons.palette_outlined,
    'Make Ginata yours',
    'Start with your business name, phone and logo. Save your changes, then preview a document.',
    'Reopen this guide from More at any time.',
    GuideTarget.brand,
  ),
  (
    Icons.holiday_village_outlined,
    'Set up your first home',
    'Add a home, set its guest limit and nightly rate, then upload a cover photo.',
    'Use units for rooms that can be booked independently.',
    GuideTarget.homes,
  ),
  (
    Icons.date_range_outlined,
    'Protect your dates',
    'Select the first and last nights in Calendar. Block nights for maintenance or choose Book for a guest.',
    'Checkout day is available for the next arrival. Check imported calendars before sharing.',
    GuideTarget.calendar,
  ),
  (
    Icons.ios_share,
    'Invite guests to book',
    'Choose one home or a collection. Preview the public link before sending it to a guest.',
    'Share the guest page. Keep calendar feed links private.',
    GuideTarget.share,
  ),
  (
    Icons.fact_check_outlined,
    'Review each request',
    'Check dates, guest count and price before approving a request. Open Stays to review confirmed bookings.',
    'A booking request is not a confirmed reservation.',
    GuideTarget.stays,
  ),
  (
    Icons.key_outlined,
    'Prepare for arrivals',
    'Send the guest check-in link to collect arrival details. Review the response before handing over keys.',
    'Check the stay and update its status when the guest arrives.',
    GuideTarget.checkins,
  ),
  (
    Icons.groups_outlined,
    'Work with your team',
    'On Premium, invite a teammate, assign their homes and give each task an owner.',
    'Use the task conversation for updates. Review completed work after checkout.',
    GuideTarget.team,
  ),
  (
    Icons.receipt_long_outlined,
    'Bill the guest',
    'Select a stay and preview its invoice. Record money received before issuing a receipt.',
    'Choose a design and check the saved logo and totals before sharing.',
    GuideTarget.invoices,
  ),
  (
    Icons.insights_outlined,
    'Close the loop',
    'Enter expenses and compare collected payments with outstanding balances. Review the next arrivals on Home.',
    'Return to More to revisit a topic or change your settings.',
    GuideTarget.finance,
  ),
];
const _staff = <_Lesson>[
  (
    Icons.home_work_outlined,
    'Find your assignments',
    'Check the homes shared with you and open a task. Read the due date and instructions before starting.',
    'Missing a home? Ask your host to assign it to your account.',
    null,
  ),
  (
    Icons.chat_bubble_outline,
    'Keep your host updated',
    'Start the task when you begin. Open its conversation to send a progress update or ask a question.',
    'Keep replies in the same task so your host has the full history.',
    null,
  ),
  (
    Icons.report_outlined,
    'Report an issue',
    'Choose Report an issue, select the affected home and describe what needs attention.',
    'For urgent safety concerns, contact the host directly too.',
    null,
  ),
  (
    Icons.task_alt,
    'Finish your shift',
    'Mark the task done after you finish. Review completed work and check for any remaining assignments.',
    'Use the guide icon to revisit these steps.',
    null,
  ),
];

Future<void> showWorkspaceTour(
  BuildContext context, {
  required bool staff,
  ValueChanged<GuideTarget>? onOpen,
}) async {
  final id = AuthService.tourProfile?.id;
  final key = 'guide_step_${id}_$staff';
  final prefs = id == null ? null : await SharedPreferences.getInstance();
  if (!context.mounted) return;
  final lessons = staff ? _staff : _hosts;
  final target = await showDialog<GuideTarget>(
    context: context,
    barrierColor: const Color(0x57030b13),
    builder: (_) => _Guide(lessons, prefs?.getInt(key) ?? 0, (i) {
      prefs?.setInt(key, i);
    }, onOpen != null),
  );
  if (context.mounted && target != null) onOpen?.call(target);
}

class _Guide extends StatefulWidget {
  const _Guide(this.lessons, this.initial, this.save, this.links);
  final List<_Lesson> lessons;
  final int initial;
  final ValueChanged<int> save;
  final bool links;
  @override
  State<_Guide> createState() => _GuideState();
}

class _GuideState extends State<_Guide> {
  late int i = widget.initial.clamp(0, widget.lessons.length - 1);
  bool index = false;
  bool expanded = false;
  Size? lastViewport;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final viewport = MediaQuery.sizeOf(context);
    if (viewport == lastViewport) return;
    lastViewport = viewport;
    // The shell replaces tabs with a sidebar during layout. Measure the new
    // destination after that frame, even if the lesson hasn't changed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && lastViewport == viewport) setState(() {});
    });
  }

  void go(int n) {
    if (n < 0 || n >= widget.lessons.length) return;
    setState(() {
      i = n;
      index = false;
      expanded = false;
    });
    widget.save(i);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.lessons;
    final (icon, title, copy, tip, target) = list[i];
    final last = i == list.length - 1;
    final quiet = MediaQuery.disableAnimationsOf(context);
    final mono = Theme.of(context).brightness == Brightness.dark;
    final accent = mono ? const Color(0xfff3f5ff) : const Color(0xff95ffdd);
    final panel = mono ? const Color(0xff191a20) : const Color(0xff092e32);
    final (route, action) = switch (target) {
      GuideTarget.brand => ('/templates', 'Profile & brand'),
      GuideTarget.homes => ('/properties', 'Homes'),
      GuideTarget.share => ('/more', 'Share homes'),
      GuideTarget.calendar => ('/calendar', 'Calendar'),
      GuideTarget.stays => ('/reservations', 'Stays'),
      GuideTarget.checkins => ('/guest-forms', 'Guest check-ins'),
      GuideTarget.team => ('/messages', 'Team tasks'),
      GuideTarget.invoices => ('/invoices', 'Invoice Studio'),
      GuideTarget.finance => ('/finances', 'Finances'),
      null => ('', ''),
    };
    final screen = MediaQuery.sizeOf(context);
    final direct = widget.links ? tourDestination(route) : null;
    final anchor = direct ?? (widget.links ? tourDestination('/more') : null);
    final sidebar = anchor != null && anchor.width > 150 && anchor.left < 60;
    final visible =
        anchor != null &&
        anchor.center.dy < screen.height &&
        anchor.center.dy > 0;
    final side = visible && sidebar;
    final bottom = visible && !sidebar && screen.height > 450;
    final slot = side ? anchor.right + 26 : 14.0;
    final width = math.min(356.0, screen.width - slot - 14);
    final dx = side
        ? slot
        : ((anchor?.center.dx ?? screen.width / 2) - width / 2).clamp(
            14.0,
            math.max(14.0, screen.width - width - 14),
          );
    final gap = bottom ? screen.height - anchor.top + 14 : 26.0;
    final seconds = quiet ? Duration.zero : const Duration(milliseconds: 1450);
    return LayoutBuilder(
      builder: (context, box) {
        final maxH = math.max(104.0, box.maxHeight - gap - 22);
        final fraction = side
            ? ((anchor.center.dy - 22) / maxH).clamp(0.0, 1.0).toDouble()
            : 1.0;
        final alignment = Alignment(-1, fraction * 2 - 1);
        return Stack(
          children: [
            Positioned(
              left: dx.toDouble(),
              width: width,
              top: 22,
              bottom: gap,
              child: AnimatedAlign(
                duration: quiet
                    ? Duration.zero
                    : const Duration(milliseconds: 230),
                curve: Curves.easeOutCubic,
                alignment: alignment,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey((i, index, expanded, quiet)),
                  tween: Tween(begin: quiet ? 1 : 0, end: 1),
                  duration: seconds,
                  builder: (context, t, child) => CustomPaint(
                    painter: _CloudEdge(
                      panel,
                      accent,
                      t,
                      side: side,
                      point: side
                          ? fraction
                          : (anchor?.center.dx ?? dx + width / 2) - dx,
                      arrow: bottom || side,
                    ),
                    child: child,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    textStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.35,
                    ),
                    child: IconTheme(
                      data: IconThemeData(color: accent, size: 20),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: maxH),
                        child: SingleChildScrollView(
                          key: ValueKey((index, i)),
                          padding: const EdgeInsets.fromLTRB(16, 6, 12, 10),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(icon, color: accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        alignment: Alignment.centerLeft,
                                        foregroundColor: accent,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                      ),
                                      onPressed: () =>
                                          setState(() => index = !index),
                                      child: Text(
                                        index
                                            ? 'Resume'
                                            : 'Topics  ${i + 1}/${list.length}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          letterSpacing: .6,
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Close guide',
                                    color: Colors.white,
                                    onPressed: () => Navigator.pop(context),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  for (int n = 0; n < list.length; n++)
                                    Expanded(
                                      child: Container(
                                        height: 3,
                                        margin: const EdgeInsets.only(right: 4),
                                        decoration: BoxDecoration(
                                          color: n <= i
                                              ? accent
                                              : Colors.white24,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              if (index)
                                for (int n = 0; n < list.length; n++)
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      alignment: Alignment.centerLeft,
                                      foregroundColor: n == i
                                          ? accent
                                          : Colors.white,
                                    ),
                                    onPressed: () => go(n),
                                    icon: Icon(list[n].$1, size: 17),
                                    label: Text(list[n].$2),
                                  )
                              else ...[
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onHorizontalDragEnd: (d) {
                                    final v = d.velocity.pixelsPerSecond.dx;
                                    if (v.abs() > 100) go(i + (v < 0 ? 1 : -1));
                                  },
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Semantics(
                                        header: true,
                                        liveRegion: true,
                                        child: Text(
                                          title,
                                          style: const TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -.35,
                                            height: 1.18,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      Text(
                                        copy,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          height: 1.42,
                                          color: Color(0xffe3ebef),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (widget.links && target != null)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          foregroundColor: accent,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                          ),
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(context, target),
                                        icon: const Icon(
                                          Icons.north_east_rounded,
                                          size: 16,
                                        ),
                                        label: Text(action),
                                      ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                      ),
                                      onPressed: () =>
                                          setState(() => expanded = !expanded),
                                      icon: Icon(
                                        expanded
                                            ? Icons.expand_less
                                            : Icons.lightbulb_outline_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        expanded ? 'Hide tip' : 'Tip',
                                      ),
                                    ),
                                  ],
                                ),
                                if (expanded)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      tip,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.white,
                                          disabledForegroundColor:
                                              Colors.white54,
                                          padding: EdgeInsets.zero,
                                        ),
                                        onPressed: i == 0
                                            ? null
                                            : () => go(i - 1),
                                        child: const Text('Back'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: accent,
                                          foregroundColor: const Color(
                                            0xff10212a,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
                                          shape: const StadiumBorder(),
                                        ),
                                        onPressed: () {
                                          if (last) {
                                            widget.save(0);
                                            Navigator.pop(context);
                                          } else {
                                            go(i + 1);
                                          }
                                        },
                                        child: Text(last ? 'Done' : 'Next'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A short edge pulse settles to a static halo. Only the decoration animates.
class _CloudEdge extends CustomPainter {
  const _CloudEdge(
    this.fill,
    this.accent,
    this.t, {
    required this.side,
    required this.point,
    required this.arrow,
  });
  final Color fill, accent;
  final double t, point;
  final bool side, arrow;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final pulse = math.sin(t * math.pi);
    final ripple = math.sin(t * math.pi * 4) * pulse * 4;
    final x = point.clamp(26.0, w - 26);
    final y = (h * point).clamp(26.0, h - 26);
    final path = Path()
      ..moveTo(24, 0)
      ..cubicTo(w * .14, -13 - ripple, w * .21, -11, w * .28, -3)
      ..cubicTo(w * .37, -22 + ripple, w * .51, -22 + ripple, w * .59, -3)
      ..cubicTo(w * .65, -13 - ripple, w * .75, -11, w * .79, 0)
      ..quadraticBezierTo(w * .86, -7, w - 25, 0)
      ..quadraticBezierTo(w, 1, w, 26)
      ..cubicTo(w + 6, h * .35, w - 5, h * .7, w, h - 24)
      ..quadraticBezierTo(w, h, w - 24, h);
    if (arrow && !side) {
      path.lineTo(x + 15, h);
      path.cubicTo(x + 7, h, x + 5, h + 12, x, h + 16);
      path.cubicTo(x - 5, h + 12, x - 7, h, x - 15, h);
    }
    path
      ..lineTo(24, h)
      ..quadraticBezierTo(0, h, 0, h - 24);
    if (arrow && side) {
      path.lineTo(0, y + 14);
      path.quadraticBezierTo(0, y + 7, -16, y);
      path.quadraticBezierTo(0, y - 7, 0, y - 14);
    }
    path
      ..lineTo(0, 24)
      ..quadraticBezierTo(0, 1, 24, 0)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = accent.withValues(alpha: .26 + .18 * pulse)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 + 4 * pulse),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.topLeft,
          radius: 1.4,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: .115), fill),
            fill,
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          colors: [
            accent,
            const Color(0x996ad5fa),
            accent,
            const Color(0x888290ee),
          ],
          begin: Alignment(-1 + t, -1),
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
    if (t < .25 && t > 0) {
      for (var n = 0; n < 3; n++) {
        final p = Offset(w * .65 + 12 * math.sin(83 * t + n), n * 3 - 2);
        canvas.drawLine(
          p,
          p + Offset(20.0 + n * 9, 0),
          Paint()
            ..color = n == 1 ? Colors.white : accent
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CloudEdge old) =>
      old.t != t ||
      old.point != point ||
      old.fill != fill ||
      old.accent != accent ||
      old.arrow != arrow ||
      old.side != side;
}
