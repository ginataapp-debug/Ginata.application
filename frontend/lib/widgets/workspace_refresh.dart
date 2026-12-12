import 'package:flutter/widgets.dart';

/// Signals automatic data refreshes to the currently visible workspace tab.
class WorkspaceRefresh extends InheritedWidget {
  const WorkspaceRefresh({
    super.key,
    required this.active,
    required this.revision,
    required super.child,
  });

  final bool active;
  final int revision;

  @override
  bool updateShouldNotify(WorkspaceRefresh oldWidget) =>
      active != oldWidget.active || revision != oldWidget.revision;
}

/// A tab loads normally on mount, then keeps its state on later refreshes.
mixin WorkspaceRefreshState<T extends StatefulWidget> on State<T> {
  WorkspaceRefresh? _refreshScope;
  bool _refreshScheduled = false;

  Future<void> refreshWorkspace();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final previous = _refreshScope;
    final current = context
        .dependOnInheritedWidgetOfExactType<WorkspaceRefresh>();
    _refreshScope = current;
    if (previous == null || current == null || !current.active) return;
    if (previous.active && current.revision == previous.revision) return;
    if (_refreshScheduled) return;

    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (mounted && _refreshScope?.active == true) {
          await refreshWorkspace();
        }
      } finally {
        _refreshScheduled = false;
      }
    });
  }
}
