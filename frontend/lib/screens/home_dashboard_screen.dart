import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/ginata_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/profile_avatar_button.dart';
import 'property_utils.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/notification_center.dart';
import 'manual_booking_dialog.dart';
import 'subscription_screen.dart';

class HomeDashboardScreen extends StatefulWidget {
  final int refreshVersion;
  final Function(int) onNavigateTab;
  final VoidCallback? onShowNotifications;

  const HomeDashboardScreen({
    super.key,
    required this.onNavigateTab,
    this.onShowNotifications,
    this.refreshVersion = 0,
  });

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  List<dynamic> _reservations = [];
  Map<String, dynamic> _financialSummary = {};
  Map<String, dynamic>? _subscription;
  String? _dismissedSubscriptionNotice;

  String get _subscriptionNoticePreference =>
      'ginata.subscription_notice.${ApiService.orgId}';

  Future<void> _dismissSubscriptionNotice(String noticeId) async {
    setState(() => _dismissedSubscriptionNotice = noticeId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_subscriptionNoticePreference, noticeId);
  }

  int _propertyCount = 0;
  bool _isLoading = true;
  bool _dashboardLoadFailed = false;
  bool? _isOnline;
  String _hostName = 'Host';
  String _profileName = 'Host';
  Map<String, dynamic>? _featuredProperty;

  @override
  void initState() {
    super.initState();
    _loadHostInfo();
    _loadDashboardData();
  }

  Future<void> _loadHostInfo() async {
    final name = await AuthService.getHostName();
    if (mounted && name.isNotEmpty) {
      setState(() {
        _profileName = name.trim();
        _hostName = _profileName.split(RegExp(r'\s+')).first;
      });
    }
  }

  @override
  void didUpdateWidget(covariant HomeDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    setState(() {
      _isLoading = true;
      _dashboardLoadFailed = false;
    });
    try {
      final results = await Future.wait([
        ApiService.fetchReservations(),
        ApiService.fetchFinancialSummary(),
        ApiService.fetchProperties(),
        ApiService.checkServerConnection(),
        ApiService.fetchSubscriptionDetails(),
        SharedPreferences.getInstance(),
      ]);
      if (!mounted) return;
      final properties = propertyMapList(results[2]);
      final preferences = results[5] as SharedPreferences;
      setState(() {
        _reservations = results[0] as List<dynamic>;
        _financialSummary = results[1] as Map<String, dynamic>;
        _propertyCount = properties.length;
        _featuredProperty = properties
            .where((property) => propertyGallery(property).isNotEmpty)
            .firstOrNull;
        _isOnline = (results[3] as ServerConnection).isOnline;
        _subscription = Map<String, dynamic>.from(results[4] as Map);
        _dismissedSubscriptionNotice = preferences.getString(
          _subscriptionNoticePreference,
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _dashboardLoadFailed = true;
          _isOnline = null;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  DateTime? _dateOnly(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  bool _isSameDay(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  Widget _trialBanner() {
    final sub = _subscription;
    if (sub == null) return const SizedBox.shrink();
    final status = '${sub['status'] ?? ''}';
    final plan = '${sub['plan'] ?? 'starter'}';
    final trialEnds = DateTime.tryParse('${sub['trial_ends_at'] ?? ''}');
    final periodEnd = DateTime.tryParse('${sub['current_period_end'] ?? ''}');
    final now = DateTime.now();

    String? noticeId;
    String? headline;
    String? detail;
    String cta = 'View Plans';
    Color accent = GinataColors.brassGold;

    if (status == 'trialing' && trialEnds != null && trialEnds.isAfter(now)) {
      final days =
          (sub['days_left_in_trial'] as num?)?.toInt() ??
          trialEnds.difference(now).inDays.clamp(1, 7);
      noticeId = 'trial:${trialEnds.toIso8601String()}';
      headline = 'Pro trial · ${days == 1 ? '1 day' : '$days days'} left';
      detail =
          'Every Pro feature is unlocked until ${GinataFormatters.formatDate(trialEnds)}. '
          'No automatic charge — your data stays safe when the trial ends.';
      cta = 'Upgrade';
    } else if (status == 'trialing') {
      noticeId = 'trial-ended:${trialEnds?.toIso8601String()}';
      headline = 'Your Pro trial has ended';
      detail =
          'Your workspace has moved to Starter with all properties and records preserved. '
          'Choose Pro or Premium to unlock more.';
      cta = 'Choose a Plan';
      accent = GinataColors.warningOchre;
    } else if ((plan == 'pro' || plan == 'premium') &&
        periodEnd != null &&
        periodEnd.difference(now).inDays <= 7) {
      noticeId = 'renewal:$plan:${periodEnd.toIso8601String()}';
      final days = periodEnd.difference(now).inDays;
      headline = days <= 0
          ? 'Your ${plan == 'pro' ? 'Pro' : 'Premium'} plan is due'
          : 'Plan renews in ${days == 1 ? '1 day' : '$days days'}';
      detail =
          'Manage M-Pesa renewal, update auto-renew or download past receipts.';
      cta = 'Manage';
      accent = days <= 0 ? GinataColors.warningOchre : GinataColors.brassGold;
    } else if (plan == 'starter' && sub['trial_used'] == true) {
      noticeId = 'starter:${trialEnds?.toIso8601String()}';
      headline = 'You are on the free Starter plan';
      detail =
          'Upgrade to Pro for Google Forms check-ins, advanced reports and up to 15 active properties.';
      cta = 'See Plans';
      accent = GinataColors.secondary;
    }

    if (headline == null ||
        noticeId == null ||
        noticeId == _dismissedSubscriptionNotice) {
      return const SizedBox.shrink();
    }
    final dismissibleNotice = noticeId;

    final noticeAccent = accent == GinataColors.warningOchre
        ? const Color(0xFFFFE2A6)
        : GinataColors.onForestMuted;
    Future<void> openSubscription() async {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
      if (mounted) await _loadDashboardData();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: GinataColors.revenueGradient,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          child: InkWell(
            onTap: openSubscription,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(9),
                      child: Icon(
                        Icons.notifications_none_rounded,
                        color: noticeAccent,
                        size: 19,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          headline,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          detail!,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: GinataColors.onForestMuted,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                cta,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: noticeAccent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: noticeAccent,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss subscription reminder',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: GinataColors.onForestMuted,
                    onPressed: () =>
                        _dismissSubscriptionNotice(dismissibleNotice),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _openManualBookingModal() async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ManualBookingDialog(),
    );
    if (result == true) {
      _loadDashboardData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Reservation saved and calendar updated!'),
            backgroundColor: GinataColors.primary,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeStays = _reservations.where((r) {
      final status = (r['reservation_status'] ?? '').toString().toLowerCase();
      return status != 'cancelled';
    }).toList();

    final pendingBal =
        double.tryParse(
          _financialSummary['pending_balance']?.toString() ?? '0',
        ) ??
        0.0;
    final gross =
        double.tryParse(
          _financialSummary['gross_revenue']?.toString() ?? '0',
        ) ??
        0.0;
    final collected =
        double.tryParse(
          _financialSummary['collected_revenue']?.toString() ?? '0',
        ) ??
        0.0;
    final netProfit =
        double.tryParse(
          _financialSummary['net_operating_profit']?.toString() ?? '0',
        ) ??
        0.0;

    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final arrivalsToday = activeStays.where((r) {
      return _isSameDay(_dateOnly(r['check_in_date']), today);
    }).length;
    final departuresToday = activeStays.where((r) {
      return _isSameDay(_dateOnly(r['check_out_date']), today);
    }).length;
    final occupiedStays = activeStays.where((r) {
      final status = (r['reservation_status'] ?? '').toString().toLowerCase();
      if (status == 'checked_in') return true;
      final checkIn = _dateOnly(r['check_in_date']);
      final checkOut = _dateOnly(r['check_out_date']);
      return checkIn != null &&
          checkOut != null &&
          !today.isBefore(checkIn) &&
          today.isBefore(checkOut);
    }).length;
    final occupancy = _propertyCount == 0
        ? 0
        : ((occupiedStays / _propertyCount) * 100).clamp(0, 100).round();

    final appearance = ThemeController.instance.appearance;
    final todaysStays = activeStays
        .where((stay) {
          return _isSameDay(_dateOnly(stay['check_in_date']), today) ||
              _isSameDay(_dateOnly(stay['check_out_date']), today);
        })
        .take(3);

    final agenda = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Today’s schedule',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => widget.onNavigateTab(2),
              child: const Text('Calendar'),
            ),
          ],
        ),
        if (todaysStays.isEmpty)
          Text(
            _isLoading ? 'Loading stays…' : 'No arrivals or departures today.',
          ),
        ...todaysStays.map((stay) => _buildScheduleCard(stay)),
      ],
    );
    final revenueCard = Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: GinataColors.revenueGradient,
        boxShadow: [
          BoxShadow(
            color: GinataColors.primary.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'REVENUE OVERVIEW',
                style: TextStyle(
                  color: GinataColors.onForestMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
              GestureDetector(
                onTap: () => widget.onNavigateTab(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Details →',
                    style: TextStyle(
                      color: GinataColors.onForestMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              GinataFormatters.formatKES(netProfit),
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Projected Net Host Profit',
            style: TextStyle(
              color: GinataColors.onForestMuted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          // Gross | Collected | Pending
          Row(
            children: [
              _revenueMetric('Gross', GinataFormatters.formatKES(gross)),
              Container(
                width: 1,
                height: 28,
                color: Colors.white24,
                margin: const EdgeInsets.symmetric(horizontal: 12),
              ),
              _revenueMetric(
                'Collected',
                GinataFormatters.formatKES(collected),
              ),
              Container(
                width: 1,
                height: 28,
                color: Colors.white24,
                margin: const EdgeInsets.symmetric(horizontal: 12),
              ),
              _revenueMetric('Pending', GinataFormatters.formatKES(pendingBal)),
            ],
          ),
          if (gross > 0) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (gross > 0) ? (collected / gross).clamp(0.0, 1.0) : 0.0,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                valueColor: const AlwaysStoppedAnimation<Color>(
                  Color(0xFF79E0A8),
                ),
                minHeight: 4,
              ),
            ),
          ],
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Image.asset(
              'assets/images/brand_mark.png',
              height: 32,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.villa,
                color: GinataColors.primaryOf(context),
                size: 28,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ginata',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w700,
                    color: GinataColors.secondaryOf(context),
                  ),
                ),
                Text(
                  'Home',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: Stack(
              children: [
                Icon(
                  Icons.notifications_outlined,
                  color: GinataColors.textPrimaryOf(context),
                ),
                if (NotificationCenter.instance.unreadCount > 0)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: GinataColors.warningOchre,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed:
                widget.onShowNotifications ?? () => widget.onNavigateTab(9),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16, left: 4),
            child: ProfileAvatarButton(name: _profileName),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboardData,
        color: GinataColors.primaryOf(context),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            // Greeting
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DateFormat(
                          'EEEE, MMM d',
                        ).format(DateTime.now()).toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                          color: GinataColors.secondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_getGreeting()}, $_hostName',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            fontFamily: appearance == GinataAppearance.boutique
                                ? 'Ginata Serif'
                                : null,
                            color: GinataColors.primaryOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Builder(
                  builder: (context) {
                    final online = _isOnline == true;
                    final checking = _isOnline == null;
                    final color = checking
                        ? GinataColors.secondary
                        : online
                        ? GinataColors.successSage
                        : GinataColors.alertTerracotta;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            checking
                                ? 'Checking'
                                : online
                                ? 'Online'
                                : 'Offline',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),

            if (_dashboardLoadFailed)
              ListTile(
                leading: const Icon(Icons.cloud_off_outlined),
                title: const Text('Could not refresh the dashboard'),
                trailing: TextButton(
                  onPressed: _loadDashboardData,
                  child: const Text('Retry'),
                ),
              ),
            _trialBanner(),

            const SizedBox(height: 20),

            if (appearance == GinataAppearance.boutique &&
                _featuredProperty != null) ...[
              _propertySpotlight(_featuredProperty!),
              const SizedBox(height: 12),
            ],
            if (appearance == GinataAppearance.classic)
              revenueCard
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 760) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        agenda,
                        const SizedBox(height: 14),
                        revenueCard,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: agenda),
                      const SizedBox(width: 18),
                      Expanded(flex: 2, child: revenueCard),
                    ],
                  );
                },
              ),
            const SizedBox(height: 16),

            // Operational snapshot
            Row(
              children: [
                Expanded(
                  child: _quickStatCard(
                    icon: Icons.donut_large_outlined,
                    label: 'Occupancy',
                    value: '$occupancy%',
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _quickStatCard(
                    icon: Icons.login_outlined,
                    label: 'Arrivals',
                    value: '$arrivalsToday',
                    color: GinataColors.successSage,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _quickStatCard(
                    icon: Icons.logout_outlined,
                    label: 'Departures',
                    value: '$departuresToday',
                    color: GinataColors.warningOchre,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${activeStays.length} active ${activeStays.length == 1 ? 'stay' : 'stays'} · '
              '$_propertyCount ${_propertyCount == 1 ? 'property' : 'properties'} · '
              '${GinataFormatters.formatKES(pendingBal)} pending',
              style: TextStyle(
                fontSize: 11,
                color: GinataColors.textMutedOf(context),
              ),
            ),

            const SizedBox(height: 20),

            // Quick Actions
            Text(
              'QUICK ACTIONS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                color: GinataColors.secondaryOf(context),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _actionCard(
                    Icons.add_circle_outline,
                    'New Booking',
                    _openManualBookingModal,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _actionCard(
                    Icons.track_changes_outlined,
                    'Stay Tracker',
                    () => widget.onNavigateTab(9),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _actionCard(
                    Icons.calendar_month_outlined,
                    'Calendar',
                    () => widget.onNavigateTab(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _actionCard(
                    Icons.account_balance_wallet_outlined,
                    'Finances',
                    () => widget.onNavigateTab(4),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),

            // Recent Stays
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Recent Stays',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onNavigateTab(3),
                  child: const Text(
                    'View All',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_isLoading)
              Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              )
            else if (_reservations.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 40,
                      color: GinataColors.secondaryOf(
                        context,
                      ).withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No stays yet',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Create your first booking to get started',
                      style: TextStyle(
                        fontSize: 13,
                        color: GinataColors.textMutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _openManualBookingModal,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Booking'),
                    ),
                  ],
                ),
              )
            else
              ..._reservations.take(3).map((res) => _buildScheduleCard(res)),

            const SizedBox(height: 20),

            // Portfolio Banner
            if (_propertyCount > 0 || _reservations.isEmpty)
              GestureDetector(
                onTap: () => widget.onNavigateTab(1),
                child: Container(
                  height: 120,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: GinataColors.portfolioGradient,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        right: -20,
                        top: -20,
                        child: Icon(
                          Icons.villa_outlined,
                          size: 140,
                          color: GinataColors.secondary.withValues(alpha: 0.1),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _propertyCount == 0
                                        ? 'GET STARTED'
                                        : 'YOUR PORTFOLIO',
                                    style: TextStyle(
                                      color: GinataColors.textMuted,
                                      fontSize: 10,
                                      letterSpacing: 1.2,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _propertyCount == 0
                                        ? 'Add Your First Estate'
                                        : '$_propertyCount ${_propertyCount == 1 ? "Property" : "Properties"} Managed',
                                    style: TextStyle(
                                      color: GinataColors.primary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: GinataColors.primary.withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.arrow_forward,
                                color: GinataColors.primary,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _propertySpotlight(Map<String, dynamic> property) {
    final photo = propertyGallery(property).first;
    final name = propertyText(property['name']).ifEmpty('Property');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onNavigateTab(1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: Image.network(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: const Icon(Icons.home_work_outlined),
                ),
              ),
            ),
            ListTile(
              title: Text(
                name,
                style: const TextStyle(
                  fontFamily: 'Ginata Serif',
                  fontSize: 20,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _revenueMetric(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: GinataColors.onForestMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: _dashboardCardSurface(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: GinataColors.textSecondaryOf(context),
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _actionCard(IconData icon, String label, VoidCallback onTap) {
    return _DashboardActionCard(
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: GinataColors.secondaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: GinataColors.primaryOf(context)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: GinataColors.textPrimaryOf(context),
              ),
            ),
          ),
          Icon(
            Icons.chevron_right,
            size: 18,
            color: GinataColors.textMutedOf(context),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleCard(dynamic res) {
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
        .trim();
    final prop = res['property'] ?? {};
    final propName = prop['name'] ?? 'Residence';
    final source = (res['booking_source'] ?? 'direct').toString().toUpperCase();
    final totalKes = GinataFormatters.formatKES(res['total_amount']);
    final status = (res['reservation_status'] ?? 'confirmed')
        .toString()
        .toLowerCase();

    Color statusColor;
    String statusLabel;
    if (status == 'confirmed') {
      statusColor = GinataColors.successSage;
      statusLabel = 'Confirmed';
    } else if (status == 'checked_in') {
      statusColor = GinataColors.primary;
      statusLabel = 'Checked In';
    } else if (status == 'cancelled') {
      statusColor = GinataColors.alertTerracotta;
      statusLabel = 'Cancelled';
    } else {
      statusColor = GinataColors.warningOchre;
      statusLabel = status[0].toUpperCase() + status.substring(1);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GinataColors.outlineVariant.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: GinataColors.surfaceContainerOf(context),
                child: Text(
                  guestName.isNotEmpty ? guestName[0] : 'G',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guestName.isNotEmpty ? guestName : 'Guest',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      propName,
                      style: TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: source.contains('AIRBNB')
                      ? const Color(0xFFFF5A5F).withValues(alpha: 0.12)
                      : source.contains('BOOKING')
                      ? const Color(0xFF003580).withValues(alpha: 0.12)
                      : GinataColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  source,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: source.contains('AIRBNB')
                        ? const Color(0xFFD93B40)
                        : source.contains('BOOKING')
                        ? const Color(0xFF003580)
                        : GinataColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: GinataColors.surfaceSubduedOf(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 7, color: statusColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    totalKes,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.primaryOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.login,
                    size: 14,
                    color: GinataColors.secondaryOf(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${res['check_in_date'] ?? ''}',
                    style: TextStyle(
                      fontSize: 11,
                      color: GinataColors.textSecondaryOf(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.logout,
                    size: 14,
                    color: GinataColors.secondaryOf(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${res['check_out_date'] ?? ''}',
                    style: TextStyle(
                      fontSize: 11,
                      color: GinataColors.textSecondaryOf(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 28),
                ),
                onPressed: () => widget.onNavigateTab(3),
                child: const Text('View', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

BoxDecoration _dashboardCardSurface(
  BuildContext context, {
  bool raised = false,
}) {
  final surface = GinataColors.surfaceOf(context);
  final highlight = Color.lerp(surface, Colors.white, 0.24)!;
  final shade = Color.lerp(surface, GinataColors.backgroundOf(context), 0.30)!;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(14),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [highlight, surface, shade],
    ),
    border: Border.all(color: Colors.white.withValues(alpha: 0.52)),
    boxShadow: [
      BoxShadow(
        color: GinataColors.primary.withValues(alpha: raised ? 0.15 : 0.07),
        blurRadius: raised ? 12 : 6,
        offset: Offset(0, raised ? 5 : 2),
      ),
    ],
  );
}

class _DashboardActionCard extends StatefulWidget {
  const _DashboardActionCard({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<_DashboardActionCard> createState() => _DashboardActionCardState();
}

class _DashboardActionCardState extends State<_DashboardActionCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reducedMotion
        ? Duration.zero
        : const Duration(milliseconds: 150);
    const radius = BorderRadius.all(Radius.circular(14));
    return AnimatedScale(
      scale: _pressed && !reducedMotion ? 0.985 : 1,
      duration: duration,
      child: AnimatedSlide(
        offset: _hovered && !_pressed && !reducedMotion
            ? const Offset(0, -0.035)
            : Offset.zero,
        duration: duration,
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: Ink(
            decoration: _dashboardCardSurface(
              context,
              raised: _hovered && !_pressed,
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: widget.onTap,
              onHover: (hovered) => setState(() => _hovered = hovered),
              onHighlightChanged: (pressed) =>
                  setState(() => _pressed = pressed),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
