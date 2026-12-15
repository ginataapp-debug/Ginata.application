import 'dart:async';
import 'package:flutter/widgets.dart';
import 'api_service.dart';

class HostNotification {
  final String id;
  final String kind;
  final String title;
  final String body;
  final String? entityType;
  final String? entityId;
  final bool isRead;
  final DateTime createdAt;

  const HostNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.entityType,
    required this.entityId,
    required this.isRead,
    required this.createdAt,
  });

  factory HostNotification.fromJson(Map<String, dynamic> json) => HostNotification(
        id: json['id'].toString(),
        kind: json['kind']?.toString() ?? 'general',
        title: json['title']?.toString() ?? 'Notification',
        body: json['body']?.toString() ?? '',
        entityType: json['entity_type']?.toString(),
        entityId: json['entity_id']?.toString(),
        isRead: json['read_at'] != null,
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
      );

  bool get isGuestUpdate => kind == 'guest_check_in' || kind == 'google_reconnect';
}

/// Polls the backend while the app is in the foreground and surfaces new host
/// notifications. The visible workspace responds to the incoming stream.
class NotificationCenter extends ChangeNotifier with WidgetsBindingObserver {
  NotificationCenter._();
  static final NotificationCenter instance = NotificationCenter._();

  static const Duration pollInterval = Duration(seconds: 20);

  final StreamController<HostNotification> _incoming = StreamController<HostNotification>.broadcast();
  Stream<HostNotification> get incoming => _incoming.stream;

  Timer? _timer;
  bool _running = false;
  int _generation = 0;
  bool _foreground = true;
  final _marking = <String>{};
  bool _polling = false;
  bool _available = true;
  String? _latestId;
  bool _primed = false;
  int unreadCount = 0;
  List<HostNotification> recent = const [];

  void start() {
    if (_running) return;
    _running = true;
    _available = true;
    _foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _schedule(immediate: true);
  }

  void stop() {
    _running = false;
    _generation++;
    _foreground = false;
    _polling = false;
    _marking.clear();
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
    _latestId = null;
    _primed = false;
    unreadCount = 0;
    recent = const [];
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_running) return;
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      _schedule(immediate: true);
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _schedule({bool immediate = false}) {
    _timer?.cancel();
    if (!_running || !_foreground || !_available) return;
    final generation = _generation;
    _timer = Timer(immediate ? Duration.zero : pollInterval, () async {
      await refresh();
      if (generation == _generation && _foreground) _schedule();
    });
  }

  Future<void> refresh() async {
    if (_polling || !_available || !_foreground || ApiService.authToken == null) return;
    final generation = _generation;
    final token = ApiService.authToken;
    bool current() => generation == _generation && _foreground && token == ApiService.authToken;
    _polling = true;
    try {
      final summary = await ApiService.fetchNotificationSummary();
      if (!current()) return;
      final latestId = summary['latest_id']?.toString();
      final unread = (summary['unread_count'] as num?)?.toInt() ?? 0;
      final changed = latestId != _latestId;
      if (changed || unread != unreadCount || !_primed) {
        final list = (await ApiService.fetchNotifications(limit: 30))
            .map((e) => HostNotification.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        if (!current()) return;
        if (_primed && changed) {
          final knownIds = recent.map((n) => n.id).toSet();
          final fresh = list.where((n) => !n.isRead && !knownIds.contains(n.id)).toList().reversed;
          for (final n in fresh) {
            _incoming.add(n);
          }
        }
        recent = list;
        _latestId = latestId;
        unreadCount = unread;
        _primed = true;
        notifyListeners();
      }
    } on ApiException catch (e) {
      if (current() && e.statusCode == 404) _available = false;
    } catch (_) {
    } finally {
      if (generation == _generation) _polling = false;
    }
  }

  Future<void> markRead(HostNotification n) async {
    if (n.isRead || !_marking.add(n.id)) return;
    final generation = _generation;
    try {
      await ApiService.markNotificationRead(n.id);
    } catch (_) {
      return;
    } finally {
      if (generation == _generation) _marking.remove(n.id);
    }
    if (generation != _generation || !recent.any((item) => item.id == n.id && !item.isRead)) return;
    recent = [
      for (final item in recent)
        item.id == n.id
            ? HostNotification(
                id: item.id,
                kind: item.kind,
                title: item.title,
                body: item.body,
                entityType: item.entityType,
                entityId: item.entityId,
                isRead: true,
                createdAt: item.createdAt,
              )
            : item,
    ];
    if (unreadCount > 0) unreadCount--;
    notifyListeners();
  }

  Future<void> markAllRead() async {
    final generation = _generation;
    try {
      await ApiService.markAllNotificationsRead();
    } catch (_) {
      return;
    }
    if (generation != _generation) return;
    unreadCount = 0;
    _primed = false;
    await refresh();
    notifyListeners();
  }
}
