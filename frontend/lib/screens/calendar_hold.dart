import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';

Future<bool> manageHold(
  BuildContext context,
  List<dynamic> properties,
  DateTime start, {
  DateTime? end,
  String? selected,
  Map? block,
}) async {
  if (properties.isEmpty) return false;
  final remove = block != null;
  String propertyId =
      block?['property_id'] ?? selected ?? properties.first['id'];
  if (!remove && properties.length > 1) {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Block dates for'),
        children: [
          for (final property in properties)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, property['id']),
              child: Text(property['name']),
            ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return false;
    propertyId = choice;
  }
  final name = properties.firstWhere(
    (item) => item['id'] == propertyId,
  )['name'];
  final today = DateUtils.dateOnly(DateTime.now());
  DateTime first;
  DateTime until;
  if (remove) {
    first = DateTime.parse(block['start_date']);
    until = DateTime.parse(block['end_date']);
  } else {
    final initial = start.isBefore(today) ? today : DateUtils.dateOnly(start);
    final last = end != null && end.isAfter(initial)
        ? DateUtils.addDaysToDate(end, -1)
        : initial;
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(initial.year + 5, 12, 31),
      initialDateRange: DateTimeRange(start: initial, end: last),
      helpText: 'Select the first and last nights to block',
      saveText: 'Review',
    );
    if (range == null || !context.mounted) return false;
    first = range.start;
    until = DateUtils.addDaysToDate(range.end, 1);
  }
  final manual = !remove || block['source'] == 'manual';
  final action = remove ? 'Unblock' : 'Block';
  final fmt = DateFormat.yMMMd();
  final lastNight = DateUtils.addDaysToDate(until, -1);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        manual ? '$action dates at $name?' : 'Channel block at $name',
      ),
      content: Text(
        'First night: ${fmt.format(first)}\nLast night: ${fmt.format(lastNight)}\n\n'
        '${manual ? (remove ? "Remove this entire block?" : "Guests can arrive again on ${fmt.format(until)} if free.") : "Manage these dates in the original channel."}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(manual ? 'Cancel' : 'Close'),
        ),
        if (manual)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final path = '/properties/$propertyId/blocks';
  final iso = DateFormat('yyyy-MM-dd');
  try {
    if (remove) {
      await ApiService.request('DELETE', "$path/${block['id']}");
    } else {
      await ApiService.request(
        'POST',
        path,
        body: {'start_date': iso.format(first), 'end_date': iso.format(until)},
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      final message =
          error is ApiException && [404, 405].contains(error.statusCode)
          ? 'Calendar blocks are unavailable on this server. Refresh or check the backend version.'
          : error.toString();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
    return false;
  }
}
