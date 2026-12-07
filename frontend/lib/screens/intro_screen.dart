import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';

/// First-run introduction: animated tree assembly, brand reveal, and the three
/// entry choices (Log In, Sign Up, About Ginata). Returning hosts never see it
/// because the completed flag is stored locally and a valid session bypasses it.
class IntroScreen extends StatefulWidget {
  static const String seenKey = 'ginata_intro_completed';

  final VoidCallback onLogIn;
  final VoidCallback onSignUp;
  final VoidCallback onSkip;

  const IntroScreen({
    super.key,
    required this.onLogIn,
    required this.onSignUp,
    required this.onSkip,
  });

  static Future<bool> hasBeenSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(seenKey) ?? false;
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(seenKey, true);
  }

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;
  bool _applePressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.of(context).disableAnimations) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _progress(
    double start,
    double end, [
    Curve curve = Curves.easeOutCubic,
  ]) {
    return Interval(start, end, curve: curve).transform(_controller.value);
  }

  Future<void> _choose(VoidCallback action) async {
    await IntroScreen.markSeen();
    if (mounted) action();
  }

  Widget _treePiece(
    String asset,
    double start,
    double end,
    Offset from, {
    double rotation = 0,
  }) {
    final t = _progress(start, end, Curves.easeOutBack);
    return Opacity(
      opacity: _progress(start, (start + end) / 2).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: Offset(from.dx * (1 - t), from.dy * (1 - t)),
        child: Transform.rotate(
          angle: rotation * (1 - t),
          child: Transform.scale(
            scale: 0.84 + 0.16 * t,
            child: Image.asset(
              asset,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
  }

  Widget _sparkle(double left, double top, double start, double end, double size) {
    final progress = _progress(start, end);
    return Positioned(
      left: left,
      top: top,
      child: Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, -10 * progress),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: const Color(0xFFD8B96F),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: GinataColors.brassGold.withValues(
                    alpha: 0.55 * progress,
                  ),
                  blurRadius: size * 2.4,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _apple() {
    final scale = _applePressed ? 1.16 : 1.0;
    return Semantics(
      button: true,
      label: 'Ginata apple. Tap to interact.',
      child: GestureDetector(
        onTap: () {
          setState(() => _applePressed = !_applePressed);
          HapticFeedback.lightImpact();
        },
        child: AnimatedScale(
          scale: scale,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutBack,
          child: AnimatedRotation(
            turns: _applePressed ? 0.03 : 0.0,
            duration: const Duration(milliseconds: 260),
            child: SizedBox(
              width: 46,
              height: 50,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: 12,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      width: 34,
                      height: 33,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _applePressed
                              ? const [Color(0xFFE86A5E), Color(0xFFB42318)]
                              : const [Color(0xFFD95B4F), Color(0xFF9F2A20)],
                        ),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(18),
                          topRight: Radius.circular(18),
                          bottomLeft: Radius.circular(16),
                          bottomRight: Radius.circular(16),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFFB42318,
                            ).withValues(alpha: 0.35),
                            blurRadius: _applePressed ? 16 : 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 3,
                    left: 25,
                    child: Transform.rotate(
                      angle: 0.6,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        width: 9,
                        height: 13,
                        decoration: const BoxDecoration(
                          color: Color(0xFF3F7D4E),
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(8),
                            bottomRight: Radius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    left: 21,
                    child: Container(
                      width: 2.5,
                      height: 10,
                      color: const Color(0xFF6B4A2B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAbout() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        maxChildSize: 0.94,
        minChildSize: 0.45,
        builder: (ctx, scrollController) => _AboutGinataSheet(
          scrollController: scrollController,
        ),
      ),
    );
  }

  Widget _choiceButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool primary = false,
  }) {
    if (primary) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: GinataColors.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: Icon(icon, size: 18),
          label: Text(
            label,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          onPressed: onPressed,
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: GinataColors.primary,
          side: const BorderSide(color: GinataColors.primary, width: 1.2),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: Icon(icon, size: 18),
        label: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        onPressed: onPressed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 860;
    final treeWidth = isWide ? 300.0 : (width < 380 ? 176.0 : 224.0);
    final treeHeight = treeWidth * 830 / 745;
    final contentOpacity = _progress(0.42, 0.82);
    final contentOffset = 22 * (1 - _progress(0.42, 0.86));
    final treeScale = 1 + 0.055 * _progress(0.78, 1.0);

    final tree = SizedBox(
      width: treeWidth,
      height: treeHeight,
      child: Transform.scale(
        scale: treeScale,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: GinataColors.brassGold.withValues(
                      alpha: 0.18 * _progress(0.70, 0.96),
                    ),
                    blurRadius: 64,
                    spreadRadius: 4,
                  ),
                ],
              ),
            ),
            _sparkle(treeWidth * 0.16, treeHeight * 0.30, 0.18, 0.64, 5),
            _sparkle(treeWidth * 0.81, treeHeight * 0.37, 0.34, 0.76, 4),
            _sparkle(treeWidth * 0.70, treeHeight * 0.12, 0.46, 0.86, 3),
            _treePiece(
              'assets/images/tree_trunk.png',
              0.00,
              0.46,
              const Offset(0, 76),
            ),
            _treePiece(
              'assets/images/tree_left.png',
              0.10,
              0.58,
              const Offset(-76, 26),
              rotation: -0.10,
            ),
            _treePiece(
              'assets/images/tree_right.png',
              0.18,
              0.66,
              const Offset(76, 26),
              rotation: 0.10,
            ),
            _treePiece(
              'assets/images/tree_top.png',
              0.28,
              0.76,
              const Offset(0, -68),
            ),
          ],
        ),
      ),
    );

    final actions = Opacity(
      opacity: contentOpacity,
      child: Transform.translate(
        offset: Offset(0, contentOffset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _choiceButton(
              label: 'Log In',
              icon: Icons.login,
              primary: true,
              onPressed: () => _choose(widget.onLogIn),
            ),
            const SizedBox(height: 10),
            _choiceButton(
              label: 'Create an Account',
              icon: Icons.person_add_alt_1_outlined,
              onPressed: () => _choose(widget.onSignUp),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: _showAbout,
              icon: const Icon(Icons.info_outline, size: 16),
              label: const Text('About Ginata'),
              style: TextButton.styleFrom(
                foregroundColor: GinataColors.secondary,
              ),
            ),
          ],
        ),
      ),
    );

    final brand = Opacity(
      opacity: contentOpacity,
      child: Transform.translate(
        offset: Offset(0, contentOffset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'assets/images/wordmark.png',
              width: isWide ? 260 : (width < 380 ? 196 : 228),
              fit: BoxFit.contain,
              semanticLabel: 'Ginata',
            ),
            const SizedBox(height: 8),
            const Text(
              'PROPERTY MANAGEMENT',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 3.2,
                color: GinataColors.secondary,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Rooted in Kenya. Grown for hosts.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: GinataColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F1),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFBF8F1), Color(0xFFF2F6F1)],
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 36, 24, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 980),
                    child: isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    tree,
                                    const SizedBox(height: 12),
                                    _apple(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 32),
                              Expanded(
                                flex: 4,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    brand,
                                    const SizedBox(height: 28),
                                    actions,
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              tree,
                              const SizedBox(height: 10),
                              _apple(),
                              const SizedBox(height: 18),
                              brand,
                              const SizedBox(height: 24),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                child: actions,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 8,
                child: TextButton(
                  onPressed: () => _choose(widget.onSkip),
                  style: TextButton.styleFrom(
                    foregroundColor: GinataColors.textSecondary,
                  ),
                  child: const Text(
                    'Skip',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AboutGinataSheet extends StatefulWidget {
  final ScrollController scrollController;

  const _AboutGinataSheet({required this.scrollController});

  @override
  State<_AboutGinataSheet> createState() => _AboutGinataSheetState();
}

class _AboutGinataSheetState extends State<_AboutGinataSheet> {
  late Future<List<dynamic>> _plansFuture;

  @override
  void initState() {
    super.initState();
    _plansFuture = ApiService.fetchSubscriptionPlans();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
      children: [
        Row(
          children: [
            Image.asset(
              'assets/images/brand_mark.png',
              width: 34,
              height: 34,
              errorBuilder: (_, _, _) => const Icon(
                Icons.park_outlined,
                color: GinataColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'About Ginata',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Ginata is a calm, complete workspace for Kenyan hosts. Manage properties, '
          'direct bookings, guest check-ins, invoices, expenses and channel calendars '
          'from one place — on the web or on your phone.',
          style: TextStyle(
            fontSize: 13,
            height: 1.6,
            color: GinataColors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        const _AboutFeature(
          icon: Icons.domain_outlined,
          title: 'Property & gallery management',
          body:
              'Photos, cover images, amenities, rates, availability and channel sync.',
        ),
        const _AboutFeature(
          icon: Icons.event_available_outlined,
          title: 'Bookings without double-ups',
          body:
              'Direct bookings, iCal imports, overlap prevention and arrival tracking.',
        ),
        const _AboutFeature(
          icon: Icons.receipt_long_outlined,
          title: 'Invoices, receipts & reports',
          body:
              'Professional documents, verified-payment revenue, expenses and exports.',
        ),
        const _AboutFeature(
          icon: Icons.how_to_reg_outlined,
          title: 'Guest forms & compliance',
          body:
              'Google Forms check-ins with review before guest records are updated.',
        ),
        const SizedBox(height: 18),
        const Text(
          'Plans',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: GinataColors.primary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Every new organisation starts with a 7-day Pro trial. No card required. '
          'Plans are billed in Kenyan Shillings and can be changed at any time.',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: GinataColors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        FutureBuilder<List<dynamic>>(
          future: _plansFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: GinataColors.primary,
                    ),
                  ),
                ),
              );
            }
            if (snapshot.hasError || (snapshot.data?.isEmpty ?? true)) {
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubdued,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Plan pricing is loaded securely from Ginata when you sign in. '
                  'Starter is free; Pro and Premium unlock more properties, '
                  'branding and staff tools.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: GinataColors.textSecondary,
                  ),
                ),
              );
            }
            return Column(
              children: [
                for (final plan in snapshot.data!)
                  _PlanPreviewCard(plan: Map<String, dynamic>.from(plan as Map)),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        const Text(
          'Your data is private to your organisation. Photos and documents are '
          'stored securely and remain available across devices.',
          style: TextStyle(
            fontSize: 11,
            height: 1.5,
            color: GinataColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _PlanPreviewCard extends StatelessWidget {
  final Map<String, dynamic> plan;

  const _PlanPreviewCard({required this.plan});

  @override
  Widget build(BuildContext context) {
    final monthly = num.tryParse('${plan['price_kes_monthly'] ?? 0}') ?? 0;
    final annual = num.tryParse('${plan['price_kes_annual'] ?? 0}') ?? 0;
    final maxProperties = plan['max_properties'];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${plan['name'] ?? 'Plan'}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primary,
                  ),
                ),
              ),
              Text(
                monthly <= 0 ? 'Free' : '${GinataFormatters.formatKES(monthly)}/mo',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primary,
                ),
              ),
            ],
          ),
          if ((plan['description'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${plan['description']}',
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: GinataColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _pill(
                maxProperties == null
                    ? 'Unlimited properties'
                    : 'Up to $maxProperties properties',
              ),
              _pill('${plan['storage_limit_mb'] ?? 0} MB storage'),
              if (annual > 0) _pill('Annual ${GinataFormatters.formatKES(annual)}'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: GinataColors.secondaryContainer.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(fontSize: 10, color: GinataColors.primary),
    ),
  );
}

class _AboutFeature extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _AboutFeature({
    required this.icon,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: GinataColors.secondaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: GinataColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: GinataColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
