import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const _pieces = [
    ('tree_trunk', Offset(0, .16), 0.0),
    ('tree_left', Offset(-.2, .08), .12),
    ('tree_right', Offset(.2, .08), .24),
    ('tree_top', Offset(0, -.18), .36),
  ];

  late final AnimationController _assembly =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 670),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onComplete();
      });

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _assembly.value = 1;
      });
    } else {
      _assembly.forward();
    }
  }

  @override
  void dispose() {
    _assembly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFFD9E5D9),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final treeSize = (constraints.maxHeight * .30).clamp(68.0, 152.0);
            return Center(
              child: Semantics(
                label: 'Loading Ginata',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RepaintBoundary(
                      child: SizedBox(
                        width: treeSize,
                        height: treeSize * 1.1,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            for (final (asset, offset, start) in _pieces)
                              _piece(asset, offset, start),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FadeTransition(
                      opacity: _assembly.drive(
                        CurveTween(
                          curve: const Interval(.55, 1, curve: Curves.easeOut),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Ginata',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Property Management',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _piece(String asset, Offset offset, double start) {
    final progress = _assembly.drive(
      CurveTween(
        curve: Interval(start, start + .58, curve: Curves.easeOutCubic),
      ),
    );
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: progress.drive(Tween(begin: offset, end: Offset.zero)),
        child: Image.asset(
          'assets/images/$asset.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          cacheWidth: 456,
        ),
      ),
    );
  }
}
