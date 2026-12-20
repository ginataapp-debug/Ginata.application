import 'message_banner.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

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
          ModalRoute.isCurrentOf(context) == true &&
          TickerMode.valuesOf(context).enabled &&
          !_saving) {
        _load(background: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        !_saving &&
        ModalRoute.isCurrentOf(context) == true &&
        TickerMode.valuesOf(context).enabled) {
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

  void _refreshAfterThreadDenial() {
    if (!mounted) return;
    ++_revision;
    setState(() => _data = null);
    _load();
  }

  bool _clearDeniedAccess(Object error) {
    if (error is! ApiException || !const {401, 403}.contains(error.statusCode)) {
      return false;
    }
    // Invalidate slower polls too, so a stale response cannot restore a board.
    ++_revision;
    setState(() {
      _data = null;
      _error = 'Access changed. Sign in again or contact the workspace owner.';
    });
    return true;
  }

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
      if (!mounted || revision != _revision || _clearDeniedAccess(error)) return;
      if (!background || _data == null) {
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
      if (mounted && !_clearDeniedAccess(error)) {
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

  List<Map<String, dynamic>> _workers(Map<String, dynamic> property) =>
      _list('members')
          .where(
            (m) =>
                m['role'] != 'viewer' &&
                (property['staff_ids'] as List).contains(m['id']),
          )
          .toList();

  Future<void> _assignTask(Map<String, dynamic> task) async {
    final property = _list(
      'properties',
    ).where((p) => p['id'] == task['property_id']).firstOrNull;
    if (property == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This home is no longer available.')),
      );
      return;
    }
    final staff = _workers(property);
    if (staff.isEmpty) {
      if (_list('members').every((m) => m['role'] == 'viewer')) {
        await _manageTeam();
      } else {
        await _editProperty(property);
      }
      if (!mounted) return;
      final next = _list(
        'properties',
      ).where((p) => p['id'] == property['id']).firstOrNull;
      final refreshed = _list(
        'tasks',
      ).where((t) => t['id'] == task['id']).firstOrNull;
      if (next != null && refreshed != null && _workers(next).isNotEmpty) {
        await _assignTask(refreshed);
      }
      return;
    }
    String choice = staff.any((member) => member['id'] == task['staff_id'])
        ? task['staff_id'] as String
        : '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Assign task'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              task['title'].toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(property['name'].toString()),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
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
            const SizedBox(height: 12),
            const Text(
              'Only staff assigned to this home can take this task. A new assignee gets a separate conversation.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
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
    final staff = _workers(property);
    String title = '',
        notes = '',
        choice = '',
        priority = 'normal',
        kind = 'other';
    final today =
        DateTime.tryParse(_data?['date']?.toString() ?? '') ??
        DateUtils.dateOnly(DateTime.now());
    DateTime? due;
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 16,
          ),
          title: const Text('New task'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    property['name'].toString(),
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    maxLength: 255,
                    decoration: const InputDecoration(
                      labelText: 'What needs doing?',
                    ),
                    validator: (_) =>
                        title.isEmpty ? 'Enter a task title.' : null,
                    onChanged: (v) => title = v.trim(),
                  ),
                  if (staff.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: choice,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Assign to'),
                      onChanged: (v) => choice = v ?? '',
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Assign later'),
                        ),
                        for (final m in staff)
                          DropdownMenuItem(
                            value: m['id'] as String,
                            child: Text(
                              m['name'].toString(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    )
                  else
                    const Text(
                      'No staff assigned to this home. Save now and assign from Open work.',
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_outlined),
                    label: Text(
                      due == null
                          ? 'Set due date'
                          : DateFormat('EEE, d MMM yyyy').format(due!),
                    ),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: due ?? today,
                        firstDate: today,
                        lastDate: DateTime(today.year + 5, 12, 31),
                      );
                      if (ctx.mounted && d != null) change(() => due = d);
                    },
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final item in [('Today', 0), ('Tomorrow', 1)])
                        ActionChip(
                          label: Text(item.$1),
                          onPressed: () => change(
                            () => due = DateUtils.addDaysToDate(today, item.$2),
                          ),
                        ),
                      if (due != null)
                        ActionChip(
                          label: const Text('Clear'),
                          onPressed: () => change(() => due = null),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Task type'),
                    items: [
                      for (final v in [
                        'Cleaning',
                        'Maintenance',
                        'Inspection',
                        'Restock',
                        'Other',
                      ])
                        DropdownMenuItem(
                          value: v.toLowerCase(),
                          child: Text(v),
                        ),
                    ],
                    onChanged: (v) => kind = v ?? kind,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: priority,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: [
                      for (final v in ['Low', 'Normal', 'High'])
                        DropdownMenuItem(
                          value: v.toLowerCase(),
                          child: Text(v),
                        ),
                    ],
                    onChanged: (v) => priority = v ?? priority,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Instructions (optional)',
                    ),
                    onChanged: (v) => notes = v.trim(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(ctx, true);
              },
              child: const Text('Create task'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await _save(() async {
      final added = await ApiService.createTask({
        'property_id': property['id'],
        'title': title,
        'kind': kind,
        'priority': priority,
        if (due != null) 'due_date': DateFormat('yyyy-MM-dd').format(due!),
        if (notes.isNotEmpty) 'notes': notes,
      });
      var feedback = 'Task created.';
      if (choice.isNotEmpty) {
        try {
          await ApiService.request(
            'PATCH',
            "/team/tasks/${added['id']}/assignment",
            body: {'staff_id': choice},
          );
          feedback = 'Task created and assigned.';
        } catch (_) {
          feedback =
              'Task saved. Check the assignment in Open work before trying again.';
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(feedback)));
      }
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
    final assignee =
        assignees[task['staff_id']] ?? task['staff_name'] ?? 'Unassigned';
    final scheme = Theme.of(context).colorScheme;
    final canMessage = _owner
        ? (task['can_message'] as bool? ?? (task['staff_id'] != null))
        : task['staff_id'] != null && _canWork;
    final archive = _owner && task['has_history'] == true;
    final label = completed
        ? 'Completed'
        : status == 'in_progress'
        ? 'In progress'
        : task['overdue'] == true
        ? 'Overdue'
        : 'Open';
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
      if (task['priority'] == 'high') 'High priority',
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
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: label == 'Overdue' ? scheme.error : scheme.primary,
              ),
            ),
            Text(
              '${task['title']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              style: TextStyle(height: 1.45, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (canMessage || archive)
              FilledButton.tonalIcon(
                onPressed: () => showDialog<void>(
                  barrierDismissible: false,
                  context: context,
                  builder: (_) => _TaskThread(
                    task: task,
                    readOnly: !canMessage,
                    onUnavailable: _refreshAfterThreadDenial,
                  ),
                ),
                icon: const Icon(Icons.forum_outlined),
                label: Text(canMessage ? 'Task messages' : 'Review history'),
              ),
            if (task['notes'] case final String notes
                when notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(notes),
            ],
            if (_owner && !completed) ...[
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
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '${property['name']}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                "${readiness[property['readiness']] ?? 'No turnover recorded'} · ${(property['staff_ids'] as List).length} assigned",
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  FilledButton.tonalIcon(
                                    icon: const Icon(Icons.add_task, size: 18),
                                    label: const Text('New task'),
                                    onPressed: busy
                                        ? null
                                        : () => _newTask(property),
                                  ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : _list('members').isEmpty
                                        ? _manageTeam
                                        : () => _editProperty(property),
                                    child: const Text('Manage team'),
                                  ),
                                ],
                              ),
                            ],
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
                    if (_list('completed').isNotEmpty)
                      ExpansionTile(
                        title: const Text('Completed work'),
                        subtitle: const Text('Review messages and photos'),
                        children: [
                          for (final t in _list('completed')) _taskCard(t),
                        ],
                      ),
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

/// Stop reading as soon as the API limit is exceeded, even when the picker
/// cannot report a size or returns stale metadata.
Future<Uint8List> readTaskPhoto(PlatformFile file) async {
  const maxBytes = 5 * 1024 * 1024;
  const invalid = FormatException('Choose a photo up to 5 MB.');
  final known = file.lengthSync();
  if (known != null && (known == 0 || known > maxBytes)) throw invalid;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in file.readAsByteStream()) {
    if (bytes.length + chunk.length > maxBytes) throw invalid;
    bytes.add(chunk);
  }
  if (bytes.isEmpty) throw invalid;
  return bytes.takeBytes();
}

class _TaskThread extends StatefulWidget {
  const _TaskThread({
    required this.task,
    required this.readOnly,
    required this.onUnavailable,
  });
  final bool readOnly;
  final VoidCallback onUnavailable;

  final Map<String, dynamic> task;

  @override
  State<_TaskThread> createState() => _TaskThreadState();
}

class _TaskThreadState extends State<_TaskThread> {
  final _text = TextEditingController();
  List<dynamic> _messages = [];
  ({String id, Uint8List bytes})? _viewing;
  Object? _error;
  bool _unavailable = false;
  late bool _readOnly = widget.readOnly;

  void _showFailure(Object error) {
    if (!mounted || _unavailable) return;
    if (error is ApiException && error.statusCode == 409) {
      _text.clear();
      setState(() {
        _readOnly = true;
        _error = 'Assignment changed. Reopen the task before replying.';
      });
      return;
    }
    if (error is ApiException &&
        const {401, 403, 404}.contains(error.statusCode)) {
      _poll?.cancel();
      ++_request;
      _text.clear();
      setState(() {
        _messages = [];
        _viewing = null;
        _unavailable = true;
      });
      widget.onUnavailable();
      return;
    }
    setState(() => _error = error is FormatException ? error.message : error);
  }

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
      if (!_sending &&
          !_checking &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
          ModalRoute.isCurrentOf(context) == true &&
          TickerMode.valuesOf(context).enabled) {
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
    if (_unavailable) return;
    final request = ++_request;
    try {
      final messages = await ApiService.fetchTaskMessages(_id);
      if (request != _request) return;
      if (mounted) {
        setState(() {
          _messages = messages;
          if (_viewing != null && !_hasPhoto(_viewing!.id)) _viewing = null;
          _error = null;
        });
      }
    } catch (error) {
      if (request == _request) _showFailure(error);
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
      _showFailure(error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _photo() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final result = await FilePicker.pickFiles(type: FileType.image);
      if (!mounted || _unavailable || result.isEmpty) return;
      final bytes = await readTaskPhoto(result.first);
      if (!mounted || _unavailable) return;
      final send = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Share task photo?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.memory(
                  bytes,
                  height: 200,
                  cacheWidth: 600,
                  errorBuilder: (_, _, _) => const Text('Unsupported image'),
                ),
                const Text(
                  'Visible to the host and assigned worker. Keep guests and personal details out of the photo.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Share photo'),
            ),
          ],
        ),
      );
      if (!mounted || _unavailable || send != true) return;
      await ApiService.upload('/tasks/$_id/photos', bytes, 'task.jpg');
      if (mounted) await _load();
    } catch (e) {
      _showFailure(e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  bool _hasPhoto(String id) => _messages.any(
    (item) => item['has_photo'] == true && item['id'].toString() == id,
  );

  Future<void> _view(String id) async {
    try {
      final bytes = await ApiService.taskPhoto(_id, id);
      if (!mounted || _unavailable || !_hasPhoto(id)) return;
      setState(() => _viewing = (id: id, bytes: bytes));
    } catch (e) {
      if (e is ApiException && e.statusCode == 404) {
        if (mounted) setState(() => _error = 'This photo is unavailable.');
      } else {
        _showFailure(e);
      }
    }
  }

  Widget _bubble(dynamic item) {
    final mine = item['mine'] == true;
    final stamp = DateTime.tryParse(item['created_at']?.toString() ?? '');
    final scheme = Theme.of(context).colorScheme;
    final ink = mine ? scheme.onPrimary : scheme.onSurface;
    final accent = mine ? scheme.onPrimary : scheme.onSurfaceVariant;
    const round = Radius.circular(21);
    const tail = Radius.circular(5);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.fromLTRB(mine ? 32 : 0, 5, mine ? 0 : 32, 5),
        padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
        constraints: const BoxConstraints(maxWidth: 365),
        decoration: BoxDecoration(
          color: mine ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: round,
            topRight: round,
            bottomLeft: mine ? round : tail,
            bottomRight: mine ? tail : round,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (item['archived'] == true)
              Text(
                'Previous assignment · ${item['staff_name'] ?? 'Former staff'}',
                style: TextStyle(color: ink, fontWeight: FontWeight.bold),
              ),
            Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  mine ? 'You' : item['author_name'].toString(),
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                if (stamp != null)
                  Text(
                    TimeOfDay.fromDateTime(stamp.toLocal()).format(context),
                    style: TextStyle(color: accent, fontSize: 11),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            if (item['has_photo'] == true)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.secondaryContainer,
                  foregroundColor: scheme.onSecondaryContainer,
                ),
                onPressed: () => _view(item['id'].toString()),
                icon: const Icon(Icons.photo_library_rounded, size: 19),
                label: const Text('View photo'),
              )
            else
              Text(
                item['body'].toString(),
                style: TextStyle(color: ink, fontSize: 15, height: 1.4),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_unavailable) {
      return AlertDialog(
        title: const Text('Conversation unavailable'),
        content: const Text(
          'This assignment or your access may have changed. Return to your tasks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      );
    }
    // Keep this route current so the thread still checks access while zoomed.
    final photo = _viewing;
    if (photo != null) {
      void closePhoto() => setState(() => _viewing = null);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) closePhoto();
        },
        child: Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Image.memory(photo.bytes, fit: BoxFit.contain),
                  ),
                ),
                CloseButton(color: Colors.white, onPressed: closePhoto),
              ],
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: !_sending,
      child: Dialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 550, maxHeight: 680),
          child: Column(
            children: [
              MessageBanner(
                title: widget.task['title'].toString(),
                subtitle:
                    widget.task['property_name']?.toString() ?? 'Task messages',
                action: TextButton(
                  onPressed: _sending ? null : () => Navigator.pop(context),
                  child: const Text(
                    'Close',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (_messages.isEmpty)
                      Text(
                        _readOnly
                            ? 'No messages to review.'
                            : 'Send an update or share a photo of the finished work.',
                      ),
                    for (final item in _messages.reversed) _bubble(item),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    '$_error',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (_sending) const LinearProgressIndicator(),
              if (_readOnly)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Read only · Previous assignment'),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Attach photo',
                        color: Theme.of(context).colorScheme.primary,
                        onPressed: _sending ? null : _photo,
                        icon: const Icon(Icons.add_photo_alternate_rounded),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _text,
                          maxLength: 2000,
                          maxLines: 2,
                          minLines: 1,
                          enabled: !_sending,
                          decoration: const InputDecoration(
                            hintText: 'Message',
                            filled: true,
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.all(
                                Radius.circular(24),
                              ),
                            ),
                            counterText: '',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      FilledButton(
                        onPressed: _sending || _text.text.trim().isEmpty
                            ? null
                            : _send,
                        child: const Text('Send'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
