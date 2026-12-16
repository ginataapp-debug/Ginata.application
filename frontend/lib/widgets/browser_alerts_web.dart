import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import '../services/api_service.dart';

@JS('ginataAlerts')
external JSPromise<JSString> _browserAlerts(JSString action, JSString key);

class BrowserAlertsButton extends StatelessWidget {
  const BrowserAlertsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Browser alerts',
    icon: const Icon(Icons.notifications_active_outlined),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => const _BrowserAlerts(),
    ),
  );
}

class _BrowserAlerts extends StatefulWidget {
  const _BrowserAlerts();
  @override
  State<_BrowserAlerts> createState() => _BrowserAlertsState();
}

class _BrowserAlertsState extends State<_BrowserAlerts> {
  static const path = '/notifications/browser';
  final _token = ApiService.authToken;
  String _state = 'loading', _key = '', _id = '', _message = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run('status');
  }

  Future<void> _run(String action) async {
    if (_busy || _token == null || _token != ApiService.authToken) return;
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      if (action == 'test') {
        await ApiService.request('POST', '$path/test', body: {'id': _id});
        _message =
            'Test accepted. Look for a Ginata notification on this device.';
        return;
      }
      if (action == 'disable') {
        await ApiService.request('POST', '$path/disable', body: {'id': _id});
        _state = 'off';
      }
      final value = await _browserAlerts(
        action.toJS,
        _key.toJS,
      ).toDart.timeout(const Duration(seconds: 40));
      if (!mounted || ApiService.authToken != _token) return;
      final info = jsonDecode(value.toDart) as Map<String, dynamic>;
      final state = info['state'];
      if (state == 'blocked' || state == 'unsupported' || state == 'failed') {
        _state = state;
        return;
      }
      _id = info['id'] ?? '';
      if (action == 'status') {
        final config = await ApiService.request('GET', path);
        _key = config['key'];
        _state = (config['registered'] as List).contains(_id) ? 'on' : 'off';
      } else if (action == 'enable' && state == 'on') {
        await ApiService.request('POST', path, body: info['device']);
        _state = 'on';
      }
    } on ApiException catch (e) {
      if (e.statusCode == 410 || e.statusCode == 404) _state = 'off';
      if (action == 'status') _state = 'failed';
      _message = e.statusCode == 429
          ? 'Wait 30 seconds before another test.'
          : 'Could not confirm the change. Check your connection.';
    } catch (_) {
      _state = 'failed';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final description = switch (_state) {
      'on' =>
        'Alerts are on for this browser. Guest details stay private. Signing out ends delivery.',
      'off' =>
        'Get updates even when Ginata is closed. Only a short, private notice appears on your lock screen.',
      'unsupported' =>
        'Try Chrome on Android or a desktop browser. On iPhone, add Ginata to your Home Screen and open it there.',
      'blocked' =>
        'Notifications are blocked. Allow notifications in the browser settings for this site, then open this panel again.',
      'failed' =>
        'Browser alerts are unavailable. Check the network and notification permissions.',
      _ => 'Checking this browser…',
    };
    return AlertDialog(
      title: const Text('Browser alerts'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(description),
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: LinearProgressIndicator(),
            ),
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(_message)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (_state == 'on')
          TextButton(
            onPressed: _busy ? null : () => _run('disable'),
            child: const Text('Turn off'),
          ),
        if (_state == 'on')
          FilledButton(
            onPressed: _busy ? null : () => _run('test'),
            child: const Text('Send test'),
          ),
        if (_state == 'off' && _key.isNotEmpty)
          FilledButton(
            onPressed: _busy ? null : () => _run('enable'),
            child: const Text('Enable alerts'),
          ),
        if (_state == 'failed')
          FilledButton(
            onPressed: _busy ? null : () => _run('status'),
            child: const Text('Try again'),
          ),
      ],
    );
  }
}
