import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';

Future<void> showNewUserTour(BuildContext context) async {
  final profile = AuthService.tourProfile;
  final createdAt = profile?.createdAt;
  if (profile == null || profile.id.isEmpty || createdAt == null ||
      DateTime.now().toUtc().difference(createdAt.toUtc()) > const Duration(days: 1)) return;
  final prefs = await SharedPreferences.getInstance();
  final key = 'workspace_tour_seen_${profile.id}';
  if (!context.mounted || prefs.getBool(key) == true) return;
  await showWorkspaceTour(context, staff: profile.role != 'owner');
  await prefs.setBool(key, true);
}

Future<void> showWorkspaceTour(BuildContext context, {required bool staff}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _WorkspaceTour(staff: staff),
    );

class _WorkspaceTour extends StatefulWidget {
  const _WorkspaceTour({required this.staff});
  final bool staff;

  @override
  State<_WorkspaceTour> createState() => _WorkspaceTourState();
}

class _WorkspaceTourState extends State<_WorkspaceTour> {
  int _index = 0;

  static const _hostSteps = [
    (Icons.storefront_outlined, 'Set up your business',
      'In Settings, add your profile photo. Open Organisation & Branding to set your business name, contact details and logo.'),
    (Icons.apartment_outlined, 'Add and share a property',
      'Open Estates and add your first property. Upload photos, choose a cover and use Share listing to send guests a link.'),
    (Icons.calendar_month_outlined, 'Manage your stays',
      'Use Calendar for availability, Stays for bookings and Stay Tracker for arrivals and departures. Guest Check-ins holds submitted guest forms.'),
    (Icons.receipt_long_outlined, 'Handle payments and paperwork',
      'In Finances, track payments and expenses. Use Invoice Studio to edit records and download PDFs or Word files. Set default styles in Document Settings.'),
    (Icons.groups_outlined, 'Find your other tools',
      'Use the desktop sidebar or More on your phone for message templates, reports, notifications, and Team & Permissions.'),
  ];

  static const _staffSteps = [
    (Icons.person_outline, 'Set up your account',
      'Sign in with the email your manager invited. Use the profile button to add your own photo.'),
    (Icons.home_work_outlined, 'Find your assigned work',
      'My tasks shows the property, instructions and due date. Use the task menu to start or complete work.'),
    (Icons.support_agent_outlined, 'Talk to your manager',
      'Open the task and send a message in its conversation. Use the help button to replay this guide.'),
  ];

  @override
  Widget build(BuildContext context) {
    final steps = widget.staff ? _staffSteps : _hostSteps;
    final (icon, title, description) = steps[_index];
    final isLast = _index == steps.length - 1;
    return AlertDialog(
      scrollable: true,
      icon: Icon(icon),
      title: Text(title),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(description),
            const SizedBox(height: 18),
            LinearProgressIndicator(
              value: (_index + 1) / steps.length,
              semanticsLabel: 'Step ${_index + 1} of ${steps.length}',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        if (_index > 0)
          TextButton(onPressed: () => setState(() => _index--), child: const Text('Back')),
        FilledButton(
          onPressed: isLast ? () => Navigator.pop(context) : () => setState(() => _index++),
          child: Text(isLast ? 'Done' : 'Next'),
        ),
      ],
    );
  }
}
