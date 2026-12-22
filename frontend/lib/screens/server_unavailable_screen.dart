import 'package:flutter/material.dart';

class ServerUnavailableScreen extends StatefulWidget {
  final Future<void> Function() onRetry;
  final VoidCallback onSignOut;

  const ServerUnavailableScreen({
    super.key,
    required this.onRetry,
    required this.onSignOut,
  });

  @override
  State<ServerUnavailableScreen> createState() => _ServerUnavailableScreenState();
}

class _ServerUnavailableScreenState extends State<ServerUnavailableScreen>
    with WidgetsBindingObserver {
  bool checking = false;
  bool retried = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _retry();
  }

  Future<void> _retry() async {
    if (checking) return;
    setState(() => checking = true);
    try {
      // Validate the existing session directly, without a second health check.
      await widget.onRetry();
    } catch (_) {
      // A failed connection must not discard the account or expose network details.
    } finally {
      if (mounted) {
        setState(() {
          retried = true;
          checking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 390),
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 22),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                    child: const Icon(Icons.cloud_off_rounded, size: 30),
                  ),
                  const SizedBox(height: 18),
                  Text('Connection interrupted',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: colors.onSurface)),
                  const SizedBox(height: 10),
                  Semantics(liveRegion: true, child: Text(
                    checking ? 'Reconnecting to Ginata…'
                        : retried ? 'Still unable to connect. Check Wi-Fi or mobile data and try again in a moment.'
                        : 'Your session is saved. Check Wi-Fi or mobile data, then try again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(height: 1.5, color: colors.onSurfaceVariant))),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
                    onPressed: checking ? null : _retry,
                    icon: checking
                        ? const SizedBox.square(dimension: 17, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.refresh_rounded, size: 20),
                    label: Text(checking ? 'Connecting' : 'Try again'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: checking ? null : widget.onSignOut,
                    child: const Text('Sign out on this device', textAlign: TextAlign.center),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
