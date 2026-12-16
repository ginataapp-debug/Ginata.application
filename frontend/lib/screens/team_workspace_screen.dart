import 'dart:async';

import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/api_service.dart';
import 'staff_management_screen.dart';
import 'workspace_tour.dart';

/// Providing sign-out opens the staff workspace; owners enter from More.
class TeamWorkspaceScreen extends StatefulWidget {
  const TeamWorkspaceScreen({super.key, this.onSignOut, this.embedded = false});

  final bool embedded;

  final Future<void> Function()? onSignOut;

  @override
  State<TeamWorkspaceScreen> createState() => _TeamWorkspaceScreenState();
}

class _TeamWorkspaceScreenState extends State<TeamWorkspaceScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = false;
  bool _saving = false;
  Timer? _refresh;

  bool get _owner => widget.onSignOut == null;
  bool get _canWork => _data?['can_work'] == true;
  List<Map<String, dynamic>> _list(String name) =>
      (_data?[name] as List? ?? const []).cast<Map<String, dynamic>>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_owner && AuthService.tourProfile != null) {
      final key = 'staff_intro_${AuthService.tourProfile!.id}';
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || prefs.getBool(key) == true) return;
        await showWorkspaceTour(context, staff: true);
        await prefs.setBool(key, true);
      });
    }
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 12), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.isCurrentOf(context) == true && TickerMode.valuesOf(context).enabled &&
          !_saving) {
        _load(background: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_saving &&
        ModalRoute.isCurrentOf(context) == true && TickerMode.valuesOf(context).enabled) {
      _load();
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  int _revision = 0;
  bool _polling = false;
  Future<void> _load({bool background = false}) async {
    if (_loading || (background && _polling)) return;
    final revision = ++_revision;
    if (background) {
      _polling = true;
    } else {
      setState(() => _loading = true);
    }
    try {
      final data =
          await ApiService.request(
                'GET',
                _owner ? '/team/operations' : '/team/my-work',
              )
              as Map<String, dynamic>;
      if (!mounted || revision != _revision || (background && _saving)) return;
      final previousIds = _list('tasks').map((task) => task['id']).toSet();
      final newTasks = (data['tasks'] as List)
          .cast<Map>()
          .where(
            (task) =>
                task['status'] == 'open' && !previousIds.contains(task['id']),
          )
          .length;
      if (!_owner && _data != null && newTasks > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newTasks == 1
                  ? 'New task assigned.'
                  : '$newTasks new tasks assigned.',
            ),
          ),
        );
      }
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (error) {
      if (mounted && revision == _revision && (!background || _data == null)) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (background) {
        _polling = false;
      } else if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save(Future<void> Function() action, {String? message}) async {
    if (_saving || _loading) return;
    setState(() => _saving = true);
    try {
      await action();
      if (mounted && message != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _manageTeam() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const StaffManagementScreen()),
    );
    if (mounted) await _load();
  }

  Future<void> _createUpcomingTasks() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create upcoming turnovers?'),
        content: const Text(
          'Create missing tasks for up to 100 bookings checking out in the '
          'next 90 days and queue email for assigned default cleaners.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create tasks'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _save(() async {
      final result =
          await ApiService.request('POST', '/team/turnovers/backfill') as Map;
      final count = result['created'] as int;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'No missing turnovers found.'
                : 'Created $count turnover ${count == 1 ? 'task' : 'tasks'}.',
          ),
        ),
      );
    });
  }

  Future<void> _editProperty(Map<String, dynamic> property) async {
    final members = _list('members');
    final selected = (property['staff_ids'] as List).cast<String>().toSet();
    String? cleaner = property['default_cleaner_id'] as String?;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) {
          final cleaners = members.where(
            (member) =>
                member['role'] != 'viewer' && selected.contains(member['id']),
          );
          return AlertDialog(
            title: Text('Team at ${property['name']}'),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Select who can work at this property.'),
                    for (final member in members)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${member['name']}'),
                        value: selected.contains(member['id']),
                        onChanged: (checked) => change(() {
                          final id = member['id'] as String;
                          if (checked == true) {
                            selected.add(id);
                          } else {
                            selected.remove(id);
                            if (cleaner == id) cleaner = null;
                          }
                        }),
                      ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(cleaner),
                      initialValue: cleaner ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Default cleaner',
                        helperText: 'Receives turnover tasks for new bookings.',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Unassigned'),
                        ),
                        for (final member in cleaners)
                          DropdownMenuItem(
                            value: member['id'] as String,
                            child: Text(
                              '${member['name']}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (id) =>
                          change(() => cleaner = id == '' ? null : id),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Save team'),
              ),
            ],
          );
        },
      ),
    );
    if (mounted && saved == true) {
      await _save(() async {
        await ApiService.request(
          'PUT',
          "/team/properties/${property['id']}",
          body: {'staff_ids': selected.toList(), 'default_cleaner_id': cleaner},
        );
      }, message: 'Property team saved.');
    }
  }

  Future<void> _assignTask(Map<String, dynamic> task) async {
    final property = _list(
      'properties',
    ).firstWhere((p) => p['id'] == task['property_id']);
    final staff = _list('members').where(
      (member) =>
          member['role'] != 'viewer' &&
          (property['staff_ids'] as List).contains(member['id']),
    );
    String choice = staff.any((member) => member['id'] == task['staff_id'])
        ? task['staff_id'] as String
        : '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Assign task'),
        content: staff.isEmpty
            ? const Text('Assign staff to this property first.')
            : DropdownButtonFormField<String>(
                initialValue: choice,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Staff member'),
                onChanged: (id) => choice = id ?? '',
                items: [
                  const DropdownMenuItem(value: '', child: Text('Unassigned')),
                  for (final member in staff)
                    DropdownMenuItem(
                      value: member['id'] as String,
                      child: Text('${member['name']}'),
                    ),
                ],
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          if (staff.isNotEmpty)
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save assignment'),
            ),
        ],
      ),
    );
    if (mounted && saved == true) {
      await _save(() async {
        await ApiService.request(
          'PATCH',
          "/team/tasks/${task['id']}/assignment",
          body: {'staff_id': choice.isEmpty ? null : choice},
        );
      }, message: 'Assignment saved.');
    }
  }

  Future<void> _reportIssue() async {
    final properties = _list('properties');
    var id = properties.first['id'] as String;
    var title = '';
    var notes = '';
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Report an issue'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Property'),
                  onChanged: (value) => id = value ?? id,
                  items: [
                    for (final property in properties)
                      DropdownMenuItem(
                        value: property['id'] as String,
                        child: Text('${property['name']}'),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  maxLength: 150,
                  decoration: const InputDecoration(
                    labelText: 'What needs attention?',
                  ),
                  onChanged: (value) => title = value.trim(),
                  validator: (_) =>
                      title.isEmpty ? 'Enter a short title.' : null,
                ),
                TextFormField(
                  maxLength: 2000,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
                  ),
                  onChanged: (value) => notes = value.trim(),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Send report'),
          ),
        ],
      ),
    );
    if (mounted && saved == true) {
      await _save(() async {
        await ApiService.request(
          'POST',
          '/team/my-properties/$id/issues',
          body: {'title': title, if (notes.isNotEmpty) 'notes': notes},
        );
      }, message: 'Issue sent to the host.');
    }
  }

  Future<void> _updateWork(
    Map<String, dynamic> task,
    Map<String, dynamic> changes,
  ) => _save(() async {
    await ApiService.request(
      'PATCH',
      "/team/my-work/${task['id']}",
      body: changes,
    );
  });

  Future<void> _newTask(Map<String, dynamic> property) async {
    String title = '';
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text("New task · ${property['name']}"),
        content: TextField(
          autofocus: true,
          maxLength: 255,
          decoration: const InputDecoration(labelText: 'What needs doing?'),
          onChanged: (value) => title = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (title.isNotEmpty) Navigator.pop(ctx, title);
            },
            child: const Text('Create task'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    await _save(() async {
      await ApiService.createTask({
        'property_id': property['id'],
        'title': result,
      });
    });
  }

  Widget _taskCard(Map<String, dynamic> task) {
    final available = task['available'] == true;
    final status = task['status'];
    final completed = status == 'done';
    final checklist = (task['checklist'] as Map).cast<String, String>();
    final checked = (task['checked'] as List).cast<String>().toSet();
    final busy = _loading || _saving;
    final due = task['due_date'] as String?;
    final arrival = task['next_arrival_date'] as String?;
    final arrivalTime = task['next_arrival_time'] as String?;
    final assignees = {
      for (final member in _list('members')) member['id']: member['name'],
    };
    final assignee = assignees[task['staff_id']] ?? 'Unassigned';
    final alert = switch (task['assignment_alert']) {
      'pending' => 'Email queued',
      'sent' => 'Email sent',
      'failed' => 'Email failed',
      _ => null,
    };
    final detail = [
      task['property_name'],
      if (due != null)
        (task['overdue'] == true ? 'Overdue · $due' : 'Due $due'),
      if (arrival != null && !completed)
        (arrival == due
            ? 'Finish before ${arrivalTime ?? 'check-in'}'
            : 'Next arrival $arrival ${arrivalTime ?? ''}'.trim()),
      if (_owner) assignee,
      if (_owner && alert != null) alert,
      if (!available && !completed)
        task['blocked_reason']?.toString() ?? 'Opens at checkout',
    ].join('  •  ');
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${task['title']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(detail),
            if (task['staff_id'] != null && (_owner || _canWork))
              TextButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _TaskThread(task: task),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Task messages'),
              ),
            if (task['notes'] case final String notes
                when notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(notes),
            ],
            if (_owner) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: busy ? null : () => _assignTask(task),
                    child: Text(
                      task['staff_id'] == null
                          ? 'Assign staff'
                          : 'Change assignee',
                    ),
                  ),
                  if (task['kind'] == 'maintenance')
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _save(() async {
                              await ApiService.updateTask(
                                task['id'] as String,
                                {'status': 'done'},
                              );
                            }, message: 'Maintenance resolved.'),
                      child: const Text('Resolve'),
                    ),
                ],
              ),
            ] else if (_canWork && available && !completed) ...[
              if (status == 'in_progress')
                for (final item in checklist.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.value),
                    value: checked.contains(item.key),
                    onChanged: busy
                        ? null
                        : (value) => _updateWork(task, {
                            'check_item': item.key,
                            'checked': value == true,
                          }),
                  ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed:
                    busy ||
                        (status == 'in_progress' &&
                            !checked.containsAll(checklist.keys))
                    ? null
                    : () => _updateWork(task, {
                        'status': status == 'open' ? 'in_progress' : 'done',
                      }),
                child: Text(
                  status == 'open'
                      ? 'Start task'
                      : checklist.isEmpty
                      ? 'Mark done'
                      : 'Mark ready',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final properties = _list('properties');
    final tasks = _list('tasks');
    final today = _data?['date'] as String? ?? '';
    final pending = tasks.where((t) => t['status'] != 'done').toList();
    final due = pending
        .where(
          (t) =>
              t['due_date'] == null ||
              (t['due_date'] as String).compareTo(today) <= 0,
        )
        .toList();
    final busy = _loading || _saving;
    final readiness = {
      'no_turnover': 'No turnover recorded',
      'turnover_pending': 'Turnover pending',
      'ready': 'Ready',
      'needs_attention': 'Needs attention',
    };
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: Text(
          widget.embedded
              ? 'Tasks & replies'
              : _owner
              ? 'Team operations'
              : 'My work today',
        ),
        actions: [
          if (!_owner)
            IconButton(
              tooltip: 'Quick start guide',
              onPressed: () => showWorkspaceTour(context, staff: true),
              icon: const Icon(Icons.help_outline),
            ),
          if (!_owner)
            IconButton(
              tooltip: 'Sign out',
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (busy) const LinearProgressIndicator(),
                if (_error != null)
                  ListTile(
                    leading: const Icon(Icons.error_outline),
                    title: Text(_error!),
                    trailing: TextButton(
                      onPressed: busy ? null : _load,
                      child: const Text('Retry'),
                    ),
                  ),
                if (_owner)
                  OutlinedButton.icon(
                    onPressed: _manageTeam,
                    icon: const Icon(Icons.person_add_alt),
                    label: const Text('Invites and team members'),
                  ),
                if (_data != null) ...[
                  const SizedBox(height: 16),
                  if (_owner) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: busy ? null : _createUpcomingTasks,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: const Text('Create upcoming turnover tasks'),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Property readiness',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (properties.isEmpty)
                      const Text('Add a property to set up your team.'),
                    for (final property in properties)
                      Card(
                        child: ListTile(
                          leading: IconButton(
                            tooltip: 'New task',
                            icon: const Icon(Icons.add_task),
                            onPressed: busy ? null : () => _newTask(property),
                          ),
                          title: Text('${property['name']}'),
                          subtitle: Text(
                            "${readiness[property['readiness']]} · ${(property['staff_ids'] as List).length} assigned",
                          ),
                          trailing: TextButton(
                            onPressed: busy
                                ? null
                                : _list('members').isEmpty
                                ? _manageTeam
                                : () => _editProperty(property),
                            child: const Text('Manage team'),
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    Text(
                      'Open work',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (pending.isEmpty) const Text('No open property tasks.'),
                    for (final task in pending) _taskCard(task),
                  ] else ...[
                    Text(
                      '${properties.length} assigned ${properties.length == 1 ? 'property' : 'properties'}',
                    ),
                    if (properties.isNotEmpty)
                      Text(properties.map((p) => p['name']).join(' · ')),
                    if (_canWork && properties.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : _reportIssue,
                          icon: const Icon(Icons.flag_outlined),
                          label: const Text('Report an issue'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (due.isEmpty) const Text('Nothing due today.'),
                    for (final task in due) _taskCard(task),
                    if (pending.length > due.length) ...[
                      Text(
                        'Upcoming work',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final task in pending.where((t) => !due.contains(t)))
                        _taskCard(task),
                    ],
                    if (tasks.any((t) => t['status'] == 'done'))
                      ExpansionTile(
                        title: const Text('Completed work'),
                        children: [
                          for (final task in tasks.where(
                            (t) => t['status'] == 'done',
                          ))
                            _taskCard(task),
                        ],
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskThread extends StatefulWidget {
  const _TaskThread({required this.task});

  final Map<String, dynamic> task;

  @override
  State<_TaskThread> createState() => _TaskThreadState();
}

class _TaskThreadState extends State<_TaskThread> {
  final _text = TextEditingController();
  List<dynamic> _messages = [];
  Object? _error;
  bool _sending = false;
  Timer? _poll;
  bool _checking = false;
  int _request = 0;

  String get _id => widget.task['id'].toString();

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_sending && !_checking && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.isCurrentOf(context) == true && TickerMode.valuesOf(context).enabled) {
        _checking = true;
        _load().whenComplete(() => _checking = false);
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final request = ++_request;
      final messages = await ApiService.fetchTaskMessages(_id);
      if (request != _request) return;
      if (mounted) {
        setState(() {
          _messages = messages;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _send() async {
    if (_sending || _text.text.trim().isEmpty) return;
    setState(() => _sending = true);
    try {
      await ApiService.sendTaskMessage(_id, _text.text.trim());
      if (!mounted) return;
      _text.clear();
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.task['title'].toString()),
    content: SizedBox(
      width: 380,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              reverse: true,
              shrinkWrap: true,
              children: [
                if (_messages.isEmpty)
                  const ListTile(
                    title: Text(
                      'Use this conversation to coordinate the task.',
                    ),
                  ),
                for (final item in _messages.reversed)
                  ListTile(
                    dense: true,
                    title: Text(item['body'].toString()),
                    subtitle: Text(
                      item['mine'] == true
                          ? 'You'
                          : item['author_name'].toString(),
                    ),
                  ),
              ],
            ),
          ),
          if (_error != null)
            Text('Could not update the conversation: $_error'),
          TextField(
            controller: _text,
            maxLength: 2000,
            enabled: !_sending,
            decoration: const InputDecoration(labelText: 'Message'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: _sending || _text.text.trim().isEmpty ? null : _send,
        child: const Text('Send'),
      ),
    ],
  );
}
