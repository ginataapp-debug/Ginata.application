import 'package:flutter/material.dart';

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
    (Icons.storefront_outlined, 'Make Ginata yours',
      'Open More → Host Profile & Brand Studio. Add your logo in Brand, enter your contact details in Profile, then check a sample receipt in Preview. Tap Save.'),
    (Icons.apartment_outlined, 'Add your first home',
      'In Estates, add a property, set its nightly rate and choose a cover photo. Open Share listing to copy the guest link.'),
    (Icons.event_busy_outlined, 'Protect unavailable nights',
      'In Calendar, tap the crossed calendar beside +. Select the first and last nights, then review the dates. Open the block to release those nights.'),
    (Icons.hotel_outlined, 'Check in a guest',
      'Tap + in Calendar to create a booking. Confirmation creates a private form. In Stays, open the booking and tap Share check-in. Review replies in Guest Check-ins.'),
    (Icons.forum_outlined, 'Coordinate the turnover',
      'In Messages, use Templates for guests. On Premium, open Team to invite staff, assign a property and choose a cleaner. Open Task messages to discuss the job.'),
    (Icons.receipt_long_outlined, 'Close out a stay',
      'Record checkout in Stay Tracker. Check the balance in Stays, add costs in Finances and send a receipt from Invoice Studio.'),
  ];

  static const _staffSteps = [
    (Icons.home_work_outlined, 'Find your assignments',
      'My work today lists the properties and tasks assigned to you. Open Task messages to ask the host about a job.'),
    (Icons.checklist, 'Prepare the property',
      'Start the turnover once checkout is recorded. Tick each item, report any issues, then mark the job done.'),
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
            Text('Step ${_index + 1} of ${steps.length}', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 10),
            Text(description, style: const TextStyle(height: 1.45)),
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
