import 'dart:math';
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
  bool reviewSelection = false,
  void Function(DateTime first, String propertyId)? onSaved,
  VoidCallback? onUncertain,
}) async {
  if (properties.isEmpty) return false;
  final remove = block != null;
  String propertyId =
      block?['property_id'] ?? selected ?? properties.first['id'];
  if (!remove && selected == null && properties.length > 1) {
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
  } else if (reviewSelection) {
    first = DateUtils.dateOnly(start);
    until = end ?? DateUtils.addDaysToDate(first, 1);
    if (first.isBefore(today) || !until.isAfter(first)) return false;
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
  final partialAvailable =
      remove &&
      manual &&
      block['can_release_partially'] == true &&
      lastNight.isAfter(first);
  final confirmed = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(
        manual ? '$action dates at $name?' : 'Channel block at $name',
      ),
      content: Text(
        'All units at this property\nFirst night: ${fmt.format(first)}\nLast night: ${fmt.format(lastNight)}\n\n'
        '${manual ? (remove ? "Remove this entire block?" : "Guests can arrive again on ${fmt.format(until)} if free.") : "Manage these dates in the original channel."}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(manual ? 'Cancel' : 'Close'),
        ),
        if (partialAvailable)
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'partial'),
            child: const Text('Choose nights'),
          ),
        if (manual)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'whole'),
            child: Text(partialAvailable ? 'Unblock all' : action),
          ),
      ],
    ),
  );
  if (confirmed == null || !context.mounted) return false;
  final path = '/properties/$propertyId/blocks';
  final iso = DateFormat('yyyy-MM-dd');
  try {
    if (confirmed == 'partial') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: first,
        lastDate: lastNight,
        helpText: 'Select the first and last nights to unblock',
        saveText: 'Unblock nights',
      );
      if (range == null || !context.mounted) return false;
      final random = Random.secure();
      final key = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final release = {
        'start_date': iso.format(range.start),
        'end_date': iso.format(DateUtils.addDaysToDate(range.end, 1)),
        'expected_start_date': iso.format(first),
        'expected_end_date': iso.format(until),
      };
      while (true) {
        try {
          await ApiService.request(
            'POST',
            "$path/${block!['id']}/release",
            body: release,
            idempotencyKey: key,
          );
          break;
        } on ApiException catch (error) {
          if (error.statusCode != 0 || !context.mounted) rethrow;
          final retry = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Could not confirm the release'),
              content: const Text(
                'Retry the same release or return to the calendar to check its status.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Back to calendar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
          if (retry != true || !context.mounted) {
            onUncertain?.call();
            return false;
          }
        }
      }
      first = range.start;
    } else if (remove) {
      await ApiService.request('DELETE', "$path/${block['id']}");
    } else {
      await ApiService.request(
        'POST',
        path,
        body: {'start_date': iso.format(first), 'end_date': iso.format(until)},
      );
    }
    onSaved?.call(first, propertyId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            remove
                ? (confirmed == 'partial'
                      ? 'Released selected nights at $name.'
                      : 'Removed this block at $name.')
                : 'Blocked at $name through ${fmt.format(lastNight)}.',
          ),
        ),
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      onUncertain?.call();
      final message = error is ApiException && error.statusCode == 409
          ? (remove
                ? 'This block changed. Check the refreshed calendar.'
                : 'These nights overlap a stay or block. Check the refreshed calendar.')
          : error is ApiException && error.statusCode == 404 && remove
          ? 'This block is no longer available. Check the refreshed calendar.'
          : error is ApiException && [404, 405].contains(error.statusCode)
          ? 'Calendar blocks are unavailable on this server. Try again later.'
          : error.toString();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
    return false;
  }
}
