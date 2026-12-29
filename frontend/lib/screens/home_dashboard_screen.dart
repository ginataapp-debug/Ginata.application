import '../services/host_agenda.dart';
import '../widgets/holiday_snow.dart';
import '../theme/ginata_ui.dart' show GErrorState;
import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/ginata_theme.dart';
import '../theme/theme_controller.dart';
import '../widgets/profile_avatar_button.dart';
import 'property_utils.dart';
import '../widgets/lagoon_overview.dart';
import '../widgets/holiday_countdown.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/notification_center.dart';
import 'manual_booking_dialog.dart';
import 'subscription_screen.dart';

String planReminderTitle(String plan, DateTime end, DateTime now, bool autoRenew) {
  final label = plan == 'premium' ? 'Premium' : 'Pro';
  if (!end.isAfter(now)) return 'Your $label plan is due';
  final action = autoRenew ? 'renews' : 'ends';
  return '$label $action on ${GinataFormatters.formatDate(end)}';
}

class HomeDashboardScreen extends StatefulWidget {
  final Function(int) onNavigateTab;
  final VoidCallback? onShowNotifications;
  final int refreshVersion;

  const HomeDashboardScreen({
    super.key,
    required this.onNavigateTab,
    this.onShowNotifications,
    this.refreshVersion = 0,
  });

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> with VisibleWorkspaceRead<HomeDashboardScreen> {
  @override
  Future<void> readVisibleData() async {
    if (_isLoading) return;
    await _loadDashboardData();
  }


  List<dynamic> _reservations = [];
  Map<String, dynamic> _financialSummary = {};
  Map<String, dynamic>? _subscription;
  int _propertyCount = 0;
  bool _isLoading = true;
  bool _loadedOnce = false;
  Future<void>? _refresh;
  SharedPreferences? _prefs;
  String? _hiddenReminder;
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

  @override
  void didUpdateWidget(covariant HomeDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _loadDashboardData();
  }

  Future<void> _loadHostInfo() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _prefs = prefs);
    final name = await AuthService.getHostName();
    if (mounted && name.isNotEmpty) {
      setState(() {
        _profileName = name.trim();
        _hostName = _profileName.split(RegExp(r'\s+')).first;
      });
    }
  }

  Future<void> _loadDashboardData() =>
      _refresh ??= _readDashboard().whenComplete(() => _refresh = null);

  Future<void> _readDashboard() async {
    setState(() {
      _isLoading = !_loadedOnce;
      _dashboardLoadFailed = false;
    });
    try {
      final results = await Future.wait([
        ApiService.fetchReservations(),
        ApiService.fetchFinancialSummary(),
        ApiService.fetchProperties(),
        ApiService.fetchSubscriptionDetails(),
      ]);
      if (!mounted) return;
      final properties = propertyMapList(results[2]);
      setState(() {
        _reservations = results[0] as List<dynamic>;
        _financialSummary = results[1] as Map<String, dynamic>;
        _propertyCount = properties.length;
        _featuredProperty = properties
            .where((property) => propertyGallery(property).isNotEmpty)
            .firstOrNull;
        _loadedOnce = true;
        _isOnline = true;
        _subscription = Map<String, dynamic>.from(results[3] as Map);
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
      a != null && b != null && a.year == b.year && a.month == b.month && a.day == b.day;

  Widget _trialBanner() {
    final sub = _subscription;
    if (sub == null) return const SizedBox.shrink();
    final status = '${sub['status'] ?? ''}';
    final plan = '${sub['plan'] ?? 'starter'}';
    final trialEnds = DateTime.tryParse('${sub['trial_ends_at'] ?? ''}');
    final periodEnd = DateTime.tryParse('${sub['current_period_end'] ?? ''}');
    final now = DateTime.now();

    final String headline;
    if (status == 'trialing' && trialEnds != null && trialEnds.isAfter(now)) {
      final days = (sub['days_left_in_trial'] as num?)?.toInt() ??
          (trialEnds.difference(now).inMinutes / 1440).ceil().clamp(1, 7);
      headline = 'Pro trial · ${days == 1 ? '1 day' : '$days days'} left';
    } else if (status == 'trialing' && trialEnds != null) {
      headline = 'Your Pro trial has ended';
    } else if ((plan == 'pro' || plan == 'premium') &&
        periodEnd != null && !periodEnd.isAfter(now.add(const Duration(days: 7)))) {
      headline = planReminderTitle(plan, periodEnd, now, sub['auto_renew'] == true);
    } else if (plan == 'starter' && sub['trial_used'] == true) {
      headline = 'Starter plan · Compare plans';
    } else {
      return const SizedBox.shrink();
    }

    final prefs = _prefs;
    final host = AuthService.tourProfile?.id;
    final key = 'plan_notice.${prefs?.getString('host_org_id')}.$host';
    final notice = '$status:$plan:$trialEnds:$periodEnd:${sub['auto_renew']}';
    if (prefs == null || _hiddenReminder == notice || prefs.getString(key) == notice) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                );
                if (mounted) _loadDashboardData();
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
                  child: Row(children: [
                    Icon(Icons.notifications_none_rounded, size: 20, color: colors.onPrimaryContainer),
                    const SizedBox(width: 8),
                    Expanded(child: Text(headline, style: TextStyle(fontSize: 13,
                      fontWeight: FontWeight.w600, color: colors.onPrimaryContainer))),
                    Icon(Icons.chevron_right, size: 18, color: colors.onPrimaryContainer),
                  ]),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss plan reminder',
            color: colors.onPrimaryContainer,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () {
              setState(() => _hiddenReminder = notice);
              prefs.setString(key, notice);
            },
          ),
        ]),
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
    if (mounted && result == true) {
      await _refresh;
      if (!mounted) return;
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
    final scheduledStays = _reservations.where((r) {
      final status = (r['reservation_status'] ?? '').toString().toLowerCase();
      return status == 'confirmed' || status == 'checked_in' || status == 'checked_out';
    }).toList();

    final activeStays = scheduledStays.where((stay) =>
        stay['reservation_status'].toString().toLowerCase() != 'checked_out').toList();
    final pendingBal = double.tryParse(
        _financialSummary['pending_balance']?.toString() ?? '0') ?? 0.0;
    final gross = double.tryParse(
        _financialSummary['gross_revenue']?.toString() ?? '0') ?? 0.0;
    final collected = double.tryParse(
        _financialSummary['collected_revenue']?.toString() ?? '0') ?? 0.0;
    final netProfit = double.tryParse(
        _financialSummary['net_operating_profit']?.toString() ?? '0') ?? 0.0;

    final today = hostToday();
    final start = _dateOnly(_financialSummary['start_date']);
    final end = _dateOnly(_financialSummary['end_date']);
    final period = start == null || end == null ? 'Last 30 days' :
        '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM').format(end)}';
    final arrivalsToday = activeStays.where((r) {
      return _isSameDay(_dateOnly(r['check_in_date']), today);
    }).length;
    final departuresToday = scheduledStays.where((r) {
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
    final events = hostAgenda(scheduledStays, today);
    final movements = events.map((event) => event.stay).toList();
    final todaysStays = movements.take(3).toList();
    final lagoon = GinataFinish.of(context).lagoon;

    final recent = _reservations.where((r) => !movements.contains(r)).take(3).toList();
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
          Text(_isLoading ? 'Loading stays…' : 'No arrivals or departures today.'),
        ...events.take(3).map((event) => _buildScheduleCard(event.stay, event: event)),
        if (events.length > 3)
          ExpansionTile(
            title: Text('Show ${events.length - 3} more today'),
            children: events.skip(3).map((event) => _buildScheduleCard(event.stay, event: event)).toList(),
          ),
      ],
    );
    final revenueCard = Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(GinataFinish.of(context).radius(20)),
        gradient: GinataFinish.of(context).banner,
        boxShadow: [
          BoxShadow(
            color: GinataColors.primaryOf(context).withValues(alpha: 0.15),
            blurRadius: 20, offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(child: Text('REVENUE OVERVIEW',
              style: TextStyle(color: Color(0xFFE4E8E8), fontSize: 11,
                letterSpacing: 1, fontWeight: FontWeight.w700))),
            TextButton.icon(
              onPressed: () => widget.onNavigateTab(4),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              label: const Text('Details'),
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              iconAlignment: IconAlignment.end,
            ),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              GinataFormatters.formatKES(netProfit),
              style: TextStyle(
                color: Colors.white, fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Projected net profit · $period',
            style: TextStyle(
              color: const Color(0xFFE4E8E8), fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            final amounts = {'Gross': gross, 'Collected': collected, 'Pending': pendingBal};
            final stacked = box.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(13) > 15 ||
                amounts.values.any((v) => GinataFormatters.formatKES(v).length > 11);
            if (stacked) {
              return Column(children: [
                for (final entry in amounts.entries)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Text(entry.key, style: const TextStyle(color: Color(0xFFE4E8E8))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(GinataFormatters.formatKES(entry.value),
                        textAlign: TextAlign.right,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                    ])),
              ]);
            }
            return Row(children: [
              for (final entry in amounts.entries)
                _revenueMetric(entry.key, GinataFormatters.formatKES(entry.value)),
            ]);
          }),
        ],
      ),
    );

    final festive = GinataFinish.of(context).festive;
    final page = Scaffold(
      backgroundColor: lagoon ? Colors.transparent : null,
      appBar: AppBar(
        backgroundColor: lagoon ? Colors.transparent : null,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Row(
          children: [
            if (festive)
              const DecoratedBox(
                decoration: BoxDecoration(color: Color(0xff79223d), shape: BoxShape.circle),
                child: Padding(padding: EdgeInsets.all(8),
                  child: Icon(Icons.forest_rounded, color: Color(0xffffdb91), size: 21)),
              )
            else Image.asset(
              'assets/images/brand_mark.png',
              height: 32,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.villa, color: GinataColors.primaryOf(context), size: 28,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ginata',
                  style: TextStyle(
                    fontSize: 10, letterSpacing: 0.9,
                    fontWeight: FontWeight.w700, color: GinataColors.secondaryOf(context),
                  ),
                ),
                Text(
                  'Home',
                  style: TextStyle(
                    fontFamily: GinataFinish.of(context).headingFont,
                    fontSize: 18, fontWeight: FontWeight.w700,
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
                Icon(Icons.notifications_outlined, color: GinataColors.textPrimaryOf(context)),
                if (NotificationCenter.instance.unreadCount > 0)
                  Positioned(
                    top: 2, right: 2,
                    child: Container(
                      width: 8, height: 8,
                      decoration: const BoxDecoration(
                        color: GinataColors.warningOchre, shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            onPressed: widget.onShowNotifications ?? () => widget.onNavigateTab(9),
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
            const HolidayCountdown(),
            if (lagoon)
              LagoonOverview(
                host: _hostName, today: today, online: _isOnline,
                gross: gross, collected: collected, pending: pendingBal,
                profit: netProfit, period: period, loading: _isLoading,
                stays: movements, onNavigate: widget.onNavigateTab,
              )
            else Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        DateFormat('EEEE, MMM d').format(DateTime.now()).toUpperCase(),
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700,
                          letterSpacing: 1.2, color: GinataColors.secondaryOf(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${_getGreeting()}, $_hostName',
                          style: TextStyle(
                            fontSize: festive ? 23 : 19, fontWeight: festive ? FontWeight.w400 : FontWeight.w700,
                            fontFamily: festive || appearance == GinataAppearance.boutique ? 'Ginata Serif' : null,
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
                    final color = GinataColors.statusInk(context, checking
                        ? GinataColors.secondary
                        : online
                            ? GinataColors.successSage
                            : GinataColors.alertTerracotta);
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                          const SizedBox(width: 5),
                          Text(
                            checking ? 'Checking' : online ? 'Online' : 'Offline',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),

            if (_dashboardLoadFailed)
              GErrorState(
                message: 'Could not refresh the dashboard. Check your connection.',
                onRetry: _loadDashboardData,
              ),
            _trialBanner(),

            const SizedBox(height: 20),

            if (appearance == GinataAppearance.boutique &&
                _featuredProperty != null) ...[
              _propertySpotlight(_featuredProperty!),
              const SizedBox(height: 12),
            ],
            if (lagoon)
              const SizedBox.shrink()
            else if (appearance == GinataAppearance.classic)
              revenueCard
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 760) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [agenda, const SizedBox(height: 14), revenueCard],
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

            LayoutBuilder(builder: (context, box) {
              final compact = box.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(12) > 15;
              final stats = [
                (Icons.donut_large_outlined, 'Occupancy', '$occupancy%', GinataColors.primaryOf(context)),
                (Icons.login_outlined, 'Arrivals', '$arrivalsToday', GinataColors.statusInk(context, GinataColors.successSage)),
                (Icons.logout_outlined, 'Departures', '$departuresToday', GinataColors.statusInk(context, GinataColors.warningOchre)),
              ];
              if (compact) {
                return Card(child: Column(children: [
                  for (final stat in stats)
                    ListTile(leading: Icon(stat.$1, color: stat.$4),
                      title: Text(stat.$2), trailing: Text(stat.$3)),
                ]));
              }
              return Row(children: [
                for (final stat in stats) ...[
                  if (stat != stats.first) const SizedBox(width: 8),
                  Expanded(child: _quickStatCard(icon: stat.$1, label: stat.$2, value: stat.$3, color: stat.$4)),
                ],
              ]);
            }),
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

            if (appearance == GinataAppearance.classic && todaysStays.isNotEmpty) ...[
              agenda,
              const SizedBox(height: 12),
            ],
            // Quick Actions
            Text(
              'QUICK ACTIONS',
              style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700,
                letterSpacing: 1.2, color: GinataColors.secondaryOf(context),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _actionCard(Icons.add_circle_outline, 'New Booking', _openManualBookingModal)),
                const SizedBox(width: 10),
                Expanded(child: _actionCard(Icons.track_changes_outlined, 'Stay Tracker', () => widget.onNavigateTab(9))),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _actionCard(Icons.calendar_month_outlined, 'Calendar', () => widget.onNavigateTab(2))),
                const SizedBox(width: 10),
                Expanded(child: _actionCard(Icons.account_balance_wallet_outlined, 'Finances', () => widget.onNavigateTab(4))),
              ],
            ),

            const SizedBox(height: 24),

            // Recent Stays
            if (_isLoading || _reservations.isEmpty ||
                recent.isNotEmpty)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Recent Stays',
                  style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                TextButton(
                  onPressed: () => widget.onNavigateTab(3),
                  child: const Text('View All', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_isLoading)
              Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(color: GinataColors.primaryOf(context)),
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
                    Icon(Icons.calendar_today_outlined, size: 40, color: GinataColors.secondaryOf(context).withValues(alpha: 0.5)),
                    const SizedBox(height: 12),
                    Text(
                      'No stays yet',
                      style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Create your first booking to get started',
                      style: TextStyle(fontSize: 13, color: GinataColors.textMutedOf(context)),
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
              ...recent.map(_buildScheduleCard),

            const SizedBox(height: 20),

            // Portfolio Banner
            if (_propertyCount > 0 || _reservations.isEmpty)
              GestureDetector(
                onTap: () => widget.onNavigateTab(1),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 112),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: GinataFinish.of(context).banner,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -20, top: -20,
                        child: const Icon(Icons.villa_outlined, size: 140,
                          color: Colors.black12),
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
                                    _propertyCount == 0 ? 'GET STARTED' : 'YOUR PORTFOLIO',
                                    style: const TextStyle(
                                      color: Colors.white, fontSize: 12,
                                      letterSpacing: 1.2, fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _propertyCount == 0
                                        ? 'Add your first home'
                                        : '$_propertyCount ${_propertyCount == 1 ? "Property" : "Properties"} Managed',
                                    style: const TextStyle(
                                      color: Colors.white, fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    softWrap: true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.arrow_forward, color: Colors.white, size: 20),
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
    // Paint the wash once so it continues behind the toolbar and status bar.
    return DecoratedBox(
      decoration: BoxDecoration(gradient: lagoon ? LagoonOverview.wash : null),
      child: page,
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
              title: Text(name, style: const TextStyle(fontFamily: 'Ginata Serif', fontSize: 20)),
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
          Text(label, style: TextStyle(color: const Color(0xFFE4E8E8), fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _quickStatCard({required IconData icon, required String label, required String value, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariant.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _actionCard(IconData icon, String label, VoidCallback onTap) {
    return HolidaySnow(child: Material(
      color: GinataColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GinataColors.outlineVariant.withValues(alpha: 0.12)),
          ),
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
                    fontSize: 13, fontWeight: FontWeight.w600,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
              ),

            ],
          ),
        ),
      ),
    ));
  }

  Widget _buildScheduleCard(dynamic res, {HostMovement? event}) {
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'.trim();
    final prop = res['property'] ?? {};
    final propName = prop['name'] ?? 'Residence';
    final source = (res['booking_source'] ?? 'direct').toString().replaceAll('_', ' ').toUpperCase();
    final totalKes = GinataFormatters.formatKES(res['total_amount']);
    final status = (res['reservation_status'] ?? 'confirmed').toString().toLowerCase();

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
      statusLabel = status.isEmpty ? 'Unknown' : status[0].toUpperCase() + status.substring(1).replaceAll('_', ' ');
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariant.withValues(alpha: 0.12)),
      ),
      child: Column(
        children: [
          if (event != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(event.label, style: Theme.of(context).textTheme.labelLarge),
              ),
            ),
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: GinataColors.surfaceContainerOf(context),
                child: Text(
                  guestName.isNotEmpty ? guestName[0] : 'G',
                  style: TextStyle(fontWeight: FontWeight.bold, color: GinataColors.primaryOf(context)),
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
                        fontSize: 14, fontWeight: FontWeight.bold, color: GinataColors.primaryOf(context),
                      ),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      propName,
                      style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context)),
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: GinataFinish.of(context).eclipse ? Theme.of(context).colorScheme.surfaceContainerHighest : source.contains('AIRBNB')
                      ? const Color(0xFFFF5A5F).withValues(alpha: 0.12)
                      : source.contains('BOOKING')
                      ? const Color(0xFF003580).withValues(alpha: 0.12)
                      : GinataColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  source,
                  style: TextStyle(
                    fontSize: 9, fontWeight: FontWeight.bold,
                    color: GinataFinish.of(context).eclipse ? Theme.of(context).colorScheme.onSurface : source.contains('AIRBNB')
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
                      Icon(Icons.circle, size: 7, color: GinataColors.statusInk(context, statusColor)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600, color: GinataColors.statusInk(context, statusColor),
                          ),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(totalKes, style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: GinataColors.primaryOf(context))),
                )),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  for (final field in ['check_in_date', 'check_out_date'])
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(field == 'check_in_date' ? Icons.login : Icons.logout,
                          size: 14, color: GinataColors.secondaryOf(context)),
                      const SizedBox(width: 4),
                      Flexible(child: Text('${res[field] ?? ''}',
                        style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context),
                          fontWeight: FontWeight.w500))),
                    ]),
                ],
              )),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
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
