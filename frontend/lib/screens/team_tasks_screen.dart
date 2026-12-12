import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_service.dart';
import '../widgets/profile_avatar_button.dart';
import 'workspace_tour.dart';

class TeamTasksScreen extends StatefulWidget {
  const TeamTasksScreen({super.key, this.staff = false, this.onSignOut});

  final bool staff;
  final Future<void> Function()? onSignOut;

  @override
  State<TeamTasksScreen> createState() => _TeamTasksScreenState();
}

class _TeamTasksScreenState extends State<TeamTasksScreen> with WidgetsBindingObserver {
  List<dynamic> _tasks = [];
  List<dynamic> _properties = [];
  List<dynamic> _staff = [];
  bool _busy = false;
  bool _turnoverEnabled = false;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    if (widget.staff) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showNewUserTour(context);
    });
    _poll = Timer.periodic(const Duration(seconds: 30), (_) {
      if (ModalRoute.of(context)?.isCurrent == true) _load(background: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(background: true);
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load({bool background = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final results = await Future.wait<dynamic>([
        ApiService.fetchTasks(),
        if (!widget.staff && !background) ...[
          ApiService.fetchProperties(),
          ApiService.fetchStaff(),
          ApiService.fetchTaskAutomation(),
        ],
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = results.first as List;
        if (results.length > 1) {
          _properties = results[1] as List;
          _staff = (results[2]['members'] as List? ?? []).where((member) => member['is_active'] == true).toList();
          _turnoverEnabled = results[3]['turnover_enabled'] == true;
        }
        _error = null;
      });
    } catch (error) {
      if (mounted && !background) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notice(Object error) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error')));
  }

  Future<void> _setTurnover(bool enabled) async {
    try {
      final updated = await ApiService.setTaskAutomation(enabled);
      if (mounted) setState(() => _turnoverEnabled = updated['turnover_enabled'] == true);
    } catch (error) {
      _notice(error);
    }
  }

  Future<void> _editTask([Map<String, dynamic>? task]) async {
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _TaskForm(task: task, properties: _properties, staff: _staff),
    );
    if (data == null || !mounted) return;
    try {
      if (task == null) {
        await ApiService.createTask(data);
      } else {
        await ApiService.updateTask(task['id'].toString(), data);
      }
      await _load();
    } catch (error) {
      _notice(error);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> task, String status) async {
    try {
      await ApiService.updateTask(task['id'].toString(), {'status': status});
      await _load(background: true);
    } catch (error) {
      _notice(error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.staff ? 'My tasks' : 'Team tasks'),
      actions: [
        if (widget.staff) ...[
          ProfileAvatarButton(name: ApiService.hostName),
          IconButton(tooltip: 'Quick start guide', icon: const Icon(Icons.help_outline),
            onPressed: () => showWorkspaceTour(context, staff: true)),
          IconButton(tooltip: 'Sign out', icon: const Icon(Icons.logout), onPressed: widget.onSignOut),
        ] else
          IconButton(tooltip: 'Add task', icon: const Icon(Icons.add_task), onPressed: _busy ? null : _editTask),
      ],
    ),
    body: _error != null
      ? Center(child: OutlinedButton(onPressed: _load, child: Text('Could not load tasks. Retry.')))
      : ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!widget.staff)
              SwitchListTile(
                title: const Text('Schedule cleaning on checkout'),
                subtitle: const Text('New or updated bookings create a checkout task you can assign.'),
                value: _turnoverEnabled,
                onChanged: _busy ? null : _setTurnover,
              ),
            if (_busy && _tasks.isEmpty) const LinearProgressIndicator(),
            if (!_busy && _tasks.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(widget.staff
                ? 'Tasks assigned to you will appear here.' : 'Add a task to schedule work for your team.')),
            for (final raw in _tasks)
              Builder(builder: (context) {
                final task = Map<String, dynamic>.from(raw as Map);
                final status = task['status'] as String;
                final details = [task['property_name'], task['due_date'], task['notes']]
                    .whereType<String>().where((value) => value.isNotEmpty).join('\n');
                return Card(child: ListTile(
                  title: Text(task['title'].toString()),
                  subtitle: Text(details.isEmpty ? status : '$status\n$details'),
                  onTap: () => showDialog<void>(context: context, builder: (_) => _TaskThread(task: task)),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) => value == 'edit' ? _editTask(task) : _setStatus(task, value),
                    itemBuilder: (_) => [
                      if (!widget.staff) const PopupMenuItem(value: 'edit', child: Text('Schedule or assign')),
                      if (status == 'open') const PopupMenuItem(value: 'in_progress', child: Text('Start task')),
                      if (status == 'in_progress' || status == 'open')
                        const PopupMenuItem(value: 'done', child: Text('Mark complete')),
                    ],
                  ),
                ));
              }),
          ],
        ),
  );
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({this.task, required this.properties, required this.staff});

  final Map<String, dynamic>? task;
  final List<dynamic> properties;
  final List<dynamic> staff;

  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final TextEditingController _title = TextEditingController(text: widget.task?['title']?.toString());
  late final String? _existingAssignee = widget.task?['assignee']?.toString();
  late String? _assignee = widget.staff.any((member) => member['id'] == _existingAssignee)
      ? _existingAssignee : null;
  late DateTime? _due = DateTime.tryParse('${widget.task?['due_date'] ?? ''}');
  String? _property;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.task == null ? 'Add team task' : 'Schedule or assign task'),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _title, decoration: const InputDecoration(labelText: 'Task name'),
        maxLength: 255, onChanged: (_) => setState(() {})),
      if (widget.task == null)
        DropdownButtonFormField<String>(
          decoration: const InputDecoration(labelText: 'Property'),
          isExpanded: true,
          items: [for (final item in widget.properties)
            DropdownMenuItem(value: item['id'].toString(), child: Text(item['name'].toString()))],
          onChanged: (value) => _property = value,
        ),
      DropdownButtonFormField<String>(
        initialValue: _assignee ?? '',
        decoration: const InputDecoration(labelText: 'Assigned to'),
        isExpanded: true,
        items: [const DropdownMenuItem(value: '', child: Text('Unassigned')),
          for (final member in widget.staff) DropdownMenuItem(
            value: member['id'].toString(), child: Text(member['full_name'].toString()),
          )],
        onChanged: (value) => _assignee = value == '' ? null : value,
      ),
      TextButton.icon(icon: const Icon(Icons.event), label: Text(_due == null ? 'Choose due date' : DateFormat.yMMMd().format(_due!)),
        onPressed: () async {
          final today = DateUtils.dateOnly(DateTime.now());
          final date = await showDatePicker(context: context, initialDate: _due ?? today,
            firstDate: DateTime(2000), lastDate: DateTime(2200));
          if (mounted && date != null) setState(() => _due = date);
        }),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _title.text.trim().isEmpty ? null : () => Navigator.pop(context, {
        'title': _title.text.trim(), 'assignee_id': _assignee,
        if (_due != null) 'due_date': DateFormat('yyyy-MM-dd').format(_due!),
        if (widget.task == null && _property != null) 'property_id': _property,
      }), child: const Text('Save task')),
    ],
  );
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

  String get _id => widget.task['id'].toString();

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final messages = await ApiService.fetchTaskMessages(_id);
      if (mounted) setState(() { _messages = messages; _error = null; });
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
    content: SizedBox(width: 380, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: ListView(shrinkWrap: true, children: [
        if (_messages.isEmpty) const ListTile(title: Text('Use this conversation to coordinate the task.')),
        for (final item in _messages)
          ListTile(dense: true, title: Text(item['body'].toString()), subtitle: Text(item['author_name'].toString())),
      ])),
      if (_error != null) Text('Could not update the conversation: $_error'),
      TextField(controller: _text, maxLength: 2000, enabled: !_sending,
        decoration: const InputDecoration(labelText: 'Message'), onChanged: (_) => setState(() {})),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      FilledButton(onPressed: _sending || _text.text.trim().isEmpty ? null : _send, child: const Text('Send')),
    ],
  );
}
