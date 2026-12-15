import 'dart:async';
import 'package:flutter/widgets.dart';

/// A single clock for the entire workspace. Only the visible route/tab reads.
class WorkspaceUpdates extends StatefulWidget {
  const WorkspaceUpdates({super.key, required this.child});
  final Widget child;
  static final _pulse = ValueNotifier<int>(0);
  static void signal() => _pulse.value++;

  @override
  State<WorkspaceUpdates> createState() => _WorkspaceUpdatesState();
}

class _WorkspaceUpdatesState extends State<WorkspaceUpdates>
    with WidgetsBindingObserver {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule(WidgetsBinding.instance.lifecycleState);
  }

  void _schedule(AppLifecycleState? state) {
    _clock?.cancel();
    if (state != null && state != AppLifecycleState.resumed) return;
    _clock = Timer.periodic(const Duration(seconds: 45), (_) {
      WorkspaceUpdates.signal();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _schedule(state);
    if (state == AppLifecycleState.resumed) WorkspaceUpdates.signal();
  }

  @override
  void dispose() {
    _clock?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Read-only callbacks must preserve edits and selections. A pending read
/// absorbs later pulses instead of starting another copy of the same request.
mixin VisibleWorkspaceRead<T extends StatefulWidget> on State<T> {
  bool _reading = false;
  bool _visible = false;
  bool _tabEnabled = true;
  bool get readsOnTabChange => false;
  Future<void> readVisibleData();

  @override
  void initState() {
    super.initState();
    WorkspaceUpdates._pulse.addListener(_onPulse);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    final enabled = TickerMode.valuesOf(context).enabled;
    _visible = current && enabled;
    if (_visible && !_tabEnabled && readsOnTabChange) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onPulse());
    }
    _tabEnabled = enabled;
  }

  Future<void> _onPulse() async {
    if (!mounted || !_visible || _reading) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return;
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus != null &&
        focus.mounted &&
        (focus.widget is EditableText ||
            focus.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return;
    }
    _reading = true;
    try {
      await readVisibleData();
    } on Exception {
      // Background reads retain the previous view. Never retry a write.
    } finally {
      _reading = false;
    }
  }

  @override
  void dispose() {
    WorkspaceUpdates._pulse.removeListener(_onPulse);
    super.dispose();
  }
}
