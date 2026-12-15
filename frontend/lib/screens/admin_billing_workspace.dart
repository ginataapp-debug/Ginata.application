import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';

class AdminBillingWorkspace extends StatefulWidget {
  const AdminBillingWorkspace({
    super.key,
    required this.organizationId,
    required this.onChanged,
  });

  final String organizationId;
  final VoidCallback onChanged;

  @override
  State<AdminBillingWorkspace> createState() => _AdminBillingWorkspaceState();
}

enum _BillingAction {
  grant('grant_access', 'Grant or extend access', Icons.upgrade_outlined),
  renewal('stop_renewal', 'Turn off renewal', Icons.event_busy_outlined),
  cancel('cancel_now', 'End paid access now', Icons.block_outlined);

  const _BillingAction(this.key, this.label, this.icon);
  final String key;
  final String label;
  final IconData icon;
}

class _AdminBillingWorkspaceState extends State<AdminBillingWorkspace> with VisibleWorkspaceRead<AdminBillingWorkspace> {
  @override
  Future<void> readVisibleData() async {
    if (_busy) return;
    await _load();
  }


  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  String get _path => '/admin/organizations/${widget.organizationId}/billing';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ApiService.request('GET', _path);
      if (mounted) {
        setState(() => _data = Map<String, dynamic>.from(response as Map));
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm(_BillingAction action) async {
    final snapshot = _data!;
    final change = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _BillingConfirmation(
        action: action,
        name: '${snapshot['organization_name']}',
        currentPlan: '${(snapshot['subscription'] as Map)['plan']}',
      ),
    );
    if (change == null || !mounted || _busy || snapshot != _data) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ApiService.request(
        'POST',
        _path,
        body: {
          ...change,
          'action': action.key,
          'revision': snapshot['revision'],
        },
      );
      widget.onChanged();
      if (!mounted) return;
      setState(() => _data = Map<String, dynamic>.from(response as Map));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Billing change saved.')));
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 409) {
        setState(() => _data = null);
      }
      setState(() => _error = error.toString());
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(dynamic raw) {
    final date = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    return date == null
        ? 'No date set'
        : MaterialLocalizations.of(context).formatMediumDate(date);
  }

  String _title(String value) => value.isEmpty
      ? value
      : value[0].toUpperCase() + value.substring(1).replaceAll('_', ' ');

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final colors = Theme.of(context).colorScheme;
    final typography = Theme.of(context).textTheme;
    final subscription = (data?['subscription'] as Map?) ?? const {};
    final history = (data?['history'] as List?) ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Organisation billing'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  ListTile(
                    leading: Icon(Icons.error_outline, color: colors.error),
                    title: Text(_error!),
                    trailing: TextButton(
                      onPressed: _busy ? null : _load,
                      child: const Text('Try again'),
                    ),
                  ),
                if (data != null) ...[
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF123A2E),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${data['organization_name']}',
                          style: typography.headlineSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 24,
                          runSpacing: 12,
                          children: [
                            _BillingFact(
                              'Plan',
                              _title('${subscription['plan']}'),
                            ),
                            _BillingFact(
                              'Status',
                              _title('${subscription['status']}'),
                            ),
                            if (subscription['status'] == 'trialing')
                              _BillingFact(
                                'Trial ends',
                                _date(subscription['trial_ends_at']),
                              )
                            else
                              _BillingFact(
                                'Current period ends',
                                _date(subscription['current_period_end']),
                              ),
                            _BillingFact(
                              'Renewal',
                              subscription['auto_renew'] == true ? 'On' : 'Off',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Manage access', style: typography.titleLarge),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _confirm(_BillingAction.grant),
                        icon: Icon(_BillingAction.grant.icon),
                        label: Text(_BillingAction.grant.label),
                      ),
                      if (data['can_stop_renewal'] == true)
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _confirm(_BillingAction.renewal),
                          icon: Icon(_BillingAction.renewal.icon),
                          label: Text(_BillingAction.renewal.label),
                        ),
                      if (data['can_cancel_now'] == true)
                        TextButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _confirm(_BillingAction.cancel),
                          style: TextButton.styleFrom(
                            foregroundColor: colors.error,
                          ),
                          icon: Icon(_BillingAction.cancel.icon),
                          label: Text(_BillingAction.cancel.label),
                        ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Text('Billing history', style: typography.titleLarge),
                  const SizedBox(height: 8),
                  if (history.isEmpty)
                    const Text('No subscription changes recorded.'),
                  for (final Map entry in history.whereType<Map>())
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.history, size: 20),
                        title: Text(switch (entry['action']) {
                          'admin_grant_access' => 'Paid access granted',
                          'admin_stop_renewal' => 'Renewal turned off',
                          'admin_cancel_now' => 'Paid access ended',
                          final action => _title('${action ?? ''}'),
                        }),
                        subtitle: Text(
                          [
                            '${entry['actor_name']} · ${_date(entry['created_at'])}',
                            if (entry['reason'] != null) '${entry['reason']}',
                          ].join('\n'),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BillingFact extends StatelessWidget {
  const _BillingFact(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xFFD0E4D8), fontSize: 12),
      ),
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _BillingConfirmation extends StatefulWidget {
  const _BillingConfirmation({
    required this.action,
    required this.name,
    required this.currentPlan,
  });
  final _BillingAction action;
  final String name;
  final String currentPlan;

  @override
  State<_BillingConfirmation> createState() => _BillingConfirmationState();
}

class _BillingConfirmationState extends State<_BillingConfirmation> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late String _plan = widget.currentPlan == 'premium' ? 'premium' : 'pro';
  int _days = 30;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grant = widget.action == _BillingAction.grant;
    final cancel = widget.action == _BillingAction.cancel;
    final description = switch (widget.action) {
      _BillingAction.grant =>
        'Keep any longer remaining paid period when changing plans. Selecting the current paid plan adds the chosen time.',
      _BillingAction.renewal =>
        'Access continues until the current period ends.',
      _BillingAction.cancel =>
        'Move this organisation to Starter immediately. Handle any refund separately.',
    };
    return AlertDialog(
      title: Text(widget.action.label),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.name, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(description),
              const SizedBox(height: 12),
              if (grant) ...[
                DropdownButtonFormField<String>(
                  initialValue: _plan,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: const [
                    DropdownMenuItem(value: 'pro', child: Text('Pro')),
                    DropdownMenuItem(value: 'premium', child: Text('Premium')),
                  ],
                  onChanged: (value) => setState(() => _plan = value!),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _days,
                  decoration: const InputDecoration(
                    labelText: 'Access duration',
                  ),
                  items: [
                    for (final days in [30, 90, 365])
                      DropdownMenuItem(value: days, child: Text('$days days')),
                  ],
                  onChanged: (value) => setState(() => _days = value!),
                ),
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _reason,
                maxLength: 1000,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason for this change',
                ),
                validator: (value) => (value ?? '').trim().length < 3
                    ? 'Enter at least three characters.'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back'),
        ),
        FilledButton(
          style: cancel
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                )
              : null,
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'reason': _reason.text.trim(),
              if (grant) 'plan': _plan,
              if (grant) 'days': _days,
            });
          },
          child: Text(cancel ? 'Confirm cancellation' : 'Save billing change'),
        ),
      ],
    );
  }
}
