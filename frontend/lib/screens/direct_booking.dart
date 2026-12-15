import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';

const directBooking = bool.fromEnvironment('DIRECT_BOOKING');

class ShareListingDialog extends StatefulWidget {
  const ShareListingDialog({
    super.key,
    required this.id,
    required this.name,
    required this.url,
    this.cover,
  });
  final String id, name, url;
  final String? cover;
  @override
  State<ShareListingDialog> createState() => _ShareListingDialogState();
}

class _ShareListingDialogState extends State<ShareListingDialog> {
  bool? enabled;
  bool saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    if (directBooking) settings();
  }

  Future<void> settings([bool? next]) async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final data = await ApiService.request(
        next == null ? 'GET' : 'PATCH',
        '/properties/${Uri.encodeComponent(widget.id)}/booking-settings',
        body: next == null ? null : {'enabled': next},
      );
      if (mounted) setState(() => enabled = data['enabled'] as bool);
    } catch (_) {
      if (mounted) {
        setState(() {
          enabled = null;
          error = 'Could not verify booking settings.';
        });
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> share(String method) async {
    try {
      if (method == 'copy') {
        await Clipboard.setData(ClipboardData(text: widget.url));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Listing link copied.')));
          Navigator.pop(context);
        }
        return;
      }
      final link = method == 'open'
          ? Uri.parse(widget.url)
          : Uri.https('wa.me', '/', {
              'text':
                  '${widget.name}\nView photos, rates and availability for your stay.\n${widget.url}',
            });
      if (!await launchUrl(link, mode: LaunchMode.externalApplication)) {
        throw StateError('No handler');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not share. Select the link below and copy it manually.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Share with guests'),
    content: SizedBox(
      width: 410,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.cover != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                widget.cover!,
                height: 135,
                fit: BoxFit.cover,
                cacheWidth: 900,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          const SizedBox(height: 8),
          Text(widget.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          const Text(
            'Anyone with this link can see your public listing. Preview it before sharing.',
          ),
          if (directBooking && enabled != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Accept booking requests'),
              subtitle: const Text(
                'You approve each stay. Guests can still enquire when this is off.',
              ),
              value: enabled!,
              onChanged: saving ? null : settings,
            ),
          if (saving) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (directBooking && enabled == null && !saving)
            TextButton(
              onPressed: settings,
              child: const Text('Try again'),
            ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => share('open'),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Preview listing'),
          ),
          FilledButton.icon(
            onPressed: () => share('wa'),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Share on WhatsApp'),
          ),
          OutlinedButton.icon(
            onPressed: () => share('copy'),
            icon: const Icon(Icons.copy),
            label: const Text('Copy link'),
          ),
          SelectableText(
            widget.url,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class BookingRequestsScreen extends StatefulWidget {
  const BookingRequestsScreen({super.key});
  @override
  State<BookingRequestsScreen> createState() => _BookingRequestsScreenState();
}

class _BookingRequestsScreenState extends State<BookingRequestsScreen> with VisibleWorkspaceRead<BookingRequestsScreen> {
  @override
  Future<void> readVisibleData() async {
    if (busy || (rows?.length ?? 0) > pageSize) return;
    await _readRequests();
  }


  static const pageSize = 20;
  String status = 'pending';

  String mailSummary(Map event) {
    const subjects = {
      'host_pending': 'Host alert',
      'guest_pending': 'Guest acknowledgement',
      'guest_accepted': 'Guest confirmation',
      'guest_declined': 'Guest decline notice',
    };
    const states = {
      'provider_accepted': 'Accepted by email provider',
      'queued': 'Queued',
      'sending': 'Sending',
      'retry': 'Retry scheduled',
      'failed': 'Failed',
      'uncertain': 'Delivery unknown',
      'skipped': 'Skipped',
    };
    return "${subjects[event['kind']] ?? 'Notification'} · ${states[event['status']] ?? 'Unknown'}";
  }

  bool hasMore = false;
  List<dynamic>? rows;
  bool busy = false;
  String? message;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> _readRequests() async {
    final requested = status;
    final previous = rows;
    final data = await ApiService.request('GET', '/booking-requests', query: {
      'status': requested, 'limit': '${pageSize + 1}',
    }) as List<dynamic>;
    if (!mounted || busy || status != requested || !identical(previous, rows)) return;
    setState(() {
      rows = data.take(pageSize).toList();
      hasMore = data.length > pageSize;
      if (previous == null) message = null;
    });
  }

  Future<void> load([String? notice, bool append = false]) async {
    setState(() {
      busy = true;
      message = notice;
    });
    try {
      final data =
          await ApiService.request(
                'GET',
                '/booking-requests',
                query: {
                  'status': status,
                  'limit': '${pageSize + 1}',
                  if (append) 'before': rows!.last['id'],
                },
              )
              as List<dynamic>;
      if (mounted) {
        setState(() {
          final previous = append ? rows! : <dynamic>[];
          final seen = previous.map((item) => item['id']).toSet();
          final page = data
              .take(pageSize)
              .where((item) => seen.add(item['id']))
              .toList();
          rows = [...previous, ...page];
          hasMore = data.length > pageSize && page.isNotEmpty;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (!append) rows = null;
          message = '${notice ?? ''} Could not refresh requests. Please retry.'
              .trim();
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> decide(Map row, bool accept) async {
    var includeForm = false;
    final action = accept ? 'Accept' : 'Decline';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('$action ${row['reference']}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${row['name']} · ${row['property_name']}\n${row['check_in']} – ${row['check_out']}\n${row['currency']} ${row['total']}\n\n${accept ? 'Availability will be checked again before confirming this stay.' : 'This will close the request without booking these dates.'}',
            ),
            if (accept && row['can_email_check_in_form'] == true)
              StatefulBuilder(
                builder: (context, update) => CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Include private check-in form'),
                  subtitle: Text(
                    "Check the guest address first. The confirmation will go to ${row['email']}.",
                  ),
                  value: includeForm,
                  onChanged: (value) =>
                      update(() => includeForm = value == true),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(accept ? 'Confirm stay' : 'Decline request'),
          ),
        ],
      ),
    );
    if (!mounted || yes != true || busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    String notice;
    try {
      final result = await ApiService.request(
        'POST',
        '/booking-requests/${Uri.encodeComponent(row['id'])}/${action.toLowerCase()}',
        body: {if (includeForm) 'include_check_in_form': true},
      );
      if (result['status'] != (accept ? 'accepted' : 'declined')) {
        throw StateError('Unexpected response');
      }
      notice = accept
          ? 'Stay confirmed. See Stays for details.'
          : 'Request declined.';
    } catch (e) {
      notice = e is ApiException && e.statusCode == 409
          ? 'Availability or request status changed. Check the new list.'
          : 'Decision unverified. Check Stays before trying again.';
    }
    if (mounted) await load(notice);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Booking requests'),
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final tab in [
                  'pending',
                  'accepted',
                  'declined',
                  'expired',
                ])
                  ChoiceChip(
                    label: Text(tab[0].toUpperCase() + tab.substring(1)),
                    selected: status == tab,
                    onSelected: busy || status == tab
                        ? null
                        : (_) {
                            status = tab;
                            rows = null;
                            load();
                          },
                  ),
              ],
            ),
            if (busy) const LinearProgressIndicator(),
            if (message != null)
              Semantics(liveRegion: true, child: Text(message!)),
            if (rows == null && !busy)
              OutlinedButton(onPressed: load, child: const Text('Retry')),
            if (rows?.isEmpty == true && !busy)
              Text(
                status == 'pending'
                    ? 'No pending requests. New requests from your shared listings will appear here.'
                    : 'No $status requests.',
              ),
            for (final row in rows ?? [])
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${row['property_name']} · ${row['reference']}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('${row['check_in']} – ${row['check_out']}'),
                      Text(
                        "${row['guests']} ${row['guests'] == 1 ? 'guest' : 'guests'} · ${row['currency']} ${row['total']}",
                      ),
                      if (status == 'pending' || status == 'expired')
                        if (DateTime.tryParse("${row['expires_at']}")
                            case final DateTime deadline)
                          Text(
                            "${status == 'pending' ? 'Expires' : 'Expired'} · ${MaterialLocalizations.of(context).formatMediumDate(deadline.toLocal())} · ${TimeOfDay.fromDateTime(deadline.toLocal()).format(context)}",
                          ),
                      const Divider(),
                      SelectableText(
                        "${row['name']}\n${row['phone']}\n${row['email']}",
                      ),
                      const SizedBox(height: 12),
                      if ((row['mail_events'] as List?)?.isNotEmpty == true)
                        ExpansionTile(
                          title: const Text('Email status'),
                          children: [
                            for (final event in row['mail_events'])
                              ListTile(
                                title: Text(mailSummary(event)),
                                subtitle: Text(
                                  "Attempts · ${event['attempts']}",
                                ),
                              ),
                          ],
                        ),
                      if (status == 'pending')
                        Wrap(
                          spacing: 12,
                          children: [
                            FilledButton(
                              onPressed: busy ? null : () => decide(row, true),
                              child: const Text('Accept'),
                            ),
                            OutlinedButton(
                              onPressed: busy ? null : () => decide(row, false),
                              child: const Text('Decline'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            if (rows != null && hasMore)
              OutlinedButton(
                onPressed: busy ? null : () => load(null, true),
                child: const Text('Load older requests'),
              ),
          ],
        ),
      ),
    ),
  );
}
