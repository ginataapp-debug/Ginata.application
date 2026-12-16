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
  void go(int n) {
    if (n < 0 || n >= widget.lessons.length) return;
    setState(() {
      i = n;
      index = false;
    });
    widget.save(i);
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.lessons;
    final (icon, title, copy, tip, target) = list[i];
    final last = i == list.length - 1;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 560),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 14),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xff063831), Color(0xff145c49)],
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          icon: Icon(
                            index ? Icons.arrow_back : Icons.grid_view_rounded,
                          ),
                          label: Text(
                            index
                                ? 'Resume'
                                : 'Topics  ${i + 1}/${list.length}',
                          ),
                          onPressed: () => setState(() => index = !index),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close guide',
                        color: Colors.white,
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (int n = 0; n < list.length; n++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: duration,
                            height: 4,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: n <= i
                                  ? const Color(0xff94f3c8)
                                  : Colors.white24,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: index
                  ? ListView(
                      children: [
                        for (int n = 0; n < list.length; n++)
                          ListTile(
                            selected: i == n,
                            leading: Icon(list[n].$1),
                            title: Text(list[n].$2),
                            onTap: () => go(n),
                          ),
                      ],
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragEnd: (d) {
                        if (d.velocity.pixelsPerSecond.dx.abs() > 100) {
                          go(i + (d.velocity.pixelsPerSecond.dx < 0 ? 1 : -1));
                        }
                      },
                      child: AnimatedSwitcher(
                        duration: duration,
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: SlideTransition(
                            position: Tween(
                              begin: const Offset(.045, 0),
                              end: Offset.zero,
                            ).animate(a),
                            child: child,
                          ),
                        ),
                        child: SingleChildScrollView(
                          key: ValueKey(i),
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: CircleAvatar(
                                  backgroundColor: const Color(0xffd5f3e5),
                                  foregroundColor: const Color(0xff063831),
                                  radius: 26,
                                  child: Icon(icon),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                title,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                copy,
                                style: const TextStyle(
                                  height: 1.45,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 16),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.primary.withValues(alpha: .08),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Text(
                                    tip,
                                    style: const TextStyle(height: 1.4),
                                  ),
                                ),
                              ),
                              if (widget.links && target != null)
                                TextButton.icon(
                                  onPressed: () =>
                                      Navigator.pop(context, target),
                                  icon: const Icon(Icons.arrow_outward),
                                  label: const Text('Open section'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),
            if (!index)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: i == 0 ? null : () => go(i - 1),
                        child: const Text('Back'),
                      ),
                    ),
                    Expanded(
                      child: FilledButton(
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
              ),
          ],
        ),
      ),
    );
  }
}
