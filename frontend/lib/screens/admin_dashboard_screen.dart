import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../widgets/pdf_viewer.dart';
import 'admin_billing_workspace.dart';

const Map<String, String> _featureLabels = {
  'google_forms': 'Google Forms check-ins',
  'ical_sync': 'Channel iCal sync',
  'finance_export': 'Financial exports',
  'standard_branding': 'Preset brand colours',
  'logo_upload': 'Logo upload',
  'custom_branding': 'Custom branding',
  'custom_documents': 'Branded documents',
  'staff_accounts': 'Staff accounts',
};

/// Super Admin console: platform metrics, organisation controls, manual M-Pesa
/// verification, plan configuration, revenue reports and system settings.
/// Visible only to hosts flagged `is_super_admin` by the backend.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, this.onLogout});

  final VoidCallback? onLogout;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Map<String, dynamic>? _metrics;
  Map<String, dynamic>? _reports;
  Map<String, dynamic>? _revenue;
  List<dynamic> _organizations = [];
  List<dynamic> _manualPayments = [];
  List<dynamic> _plans = [];
  List<dynamic> _settings = [];
  List<dynamic> _users = [];
  List<dynamic> _adminProperties = [];
  List<dynamic> _subscriptions = [];
  List<dynamic> _auditLogs = [];
  final _orgSearch = TextEditingController();
  final _userSearch = TextEditingController();
  final _propertySearch = TextEditingController();
  final _auditOrgFilter = TextEditingController();
  String _subscriptionSearch = '';
  String _subscriptionStatus = 'all';
  String _propertyStatus = 'all';
  List<String> _partialErrors = [];
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _orgSearch.dispose();
    _userSearch.dispose();
    _propertySearch.dispose();
    _auditOrgFilter.dispose();
    super.dispose();
  }

  static const List<String> _loadLabels = [
    'Dashboard',
    'Reports',
    'Revenue',
    'Organisations',
    'Manual payments',
    'Plans',
    'Settings',
    'Users',
    'Properties',
    'Subscriptions',
    'Audit history',
  ];

  Future<_AdminLoadResult> _guard(Future<dynamic> future) async {
    try {
      return _AdminLoadResult(value: await future);
    } catch (error) {
      return _AdminLoadResult(
        error: error.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  Future<void> _load() async {
    if (_refreshing) return;
    _refreshing = true;
    final hasData =
        _metrics != null || _organizations.isNotEmpty || _plans.isNotEmpty;
    setState(() {
      _loading = !hasData;
      _error = null;
      _partialErrors = [];
    });
    final overview = _guard(ApiService.fetchAdminDashboard());
    final pending = Future.wait<_AdminLoadResult>([
      overview,
      _guard(ApiService.fetchAdminReports()),
      _guard(ApiService.fetchAdminRevenue()),
      _guard(
        ApiService.fetchAdminOrganizations(search: _orgSearch.text.trim()),
      ),
      _guard(ApiService.fetchAdminManualPayments()),
      _guard(ApiService.fetchAdminPlans()),
      _guard(ApiService.fetchAdminSettings()),
      _guard(ApiService.fetchAdminUsers()),
      _guard(ApiService.fetchAdminProperties()),
      _guard(ApiService.fetchAdminSubscriptions()),
      _guard(ApiService.fetchAdminAuditLogs(limit: 200)),
    ]);
    final dashboard = (await overview).value;
    if (mounted && dashboard is Map) {
      setState(() {
        _metrics = Map<String, dynamic>.from(dashboard);
        _loading = false;
      });
    }
    final results = await pending;
    if (!mounted) return;
    final failures = <String>[
      for (var i = 0; i < results.length; i++)
        if (results[i].error != null) '${_loadLabels[i]}: ${results[i].error}',
    ];
    setState(() {
      final reports = results[1].value;
      if (reports is Map) {
        _reports = Map<String, dynamic>.from(reports);
      }
      final revenue = results[2].value;
      if (revenue is Map) {
        _revenue = Map<String, dynamic>.from(revenue);
      }
      final organizations = results[3].value;
      if (organizations is List) _organizations = organizations;
      final manualPayments = results[4].value;
      if (manualPayments is List) _manualPayments = manualPayments;
      final plans = results[5].value;
      if (plans is List) _plans = plans;
      final settings = results[6].value;
      if (settings is List) _settings = settings;
      final users = results[7].value;
      if (users is List) _users = users;
      final properties = results[8].value;
      if (properties is List) _adminProperties = properties;
      final subscriptions = results[9].value;
      if (subscriptions is List) _subscriptions = subscriptions;
      final auditLogs = results[10].value;
      if (auditLogs is List) _auditLogs = auditLogs;
      _partialErrors = failures;
      _loading = false;
      _refreshing = false;
      if (_metrics == null && _organizations.isEmpty && _plans.isEmpty) {
        _error = failures.isEmpty
            ? 'No admin data could be loaded.'
            : failures.join('\n');
      }
    });
  }

  Future<void> _reloadOrganizations() async {
    try {
      final orgs = await ApiService.fetchAdminOrganizations(
        search: _orgSearch.text.trim(),
      );
      if (mounted) setState(() => _organizations = orgs);
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _reloadUsers() async {
    try {
      final users = await ApiService.fetchAdminUsers();
      if (mounted) setState(() => _users = users);
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _reloadAdminProperties() async {
    try {
      final properties = await ApiService.fetchAdminProperties();
      if (mounted) setState(() => _adminProperties = properties);
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _reloadSubscriptions() async {
    try {
      final subscriptions = await ApiService.fetchAdminSubscriptions();
      if (mounted) setState(() => _subscriptions = subscriptions);
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _reloadAuditLogs() async {
    try {
      final logs = await ApiService.fetchAdminAuditLogs(limit: 200);
      if (mounted) setState(() => _auditLogs = logs);
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  void _notice(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error
              ? GinataColors.alertTerracotta
              : GinataColors.primary,
        ),
      );
  }

  static const _sections = <(String, IconData)>[
    ('Overview', Icons.space_dashboard_outlined),
    ('Organisations', Icons.business_outlined),
    ('Users & Staff', Icons.people_outline),
    ('Properties', Icons.home_work_outlined),
    ('Subscriptions', Icons.card_membership_outlined),
    ('Trials', Icons.timer_outlined),
    ('Payments', Icons.receipt_long_outlined),
    ('Plans', Icons.layers_outlined),
    ('Revenue', Icons.show_chart),
    ('Reports', Icons.bar_chart_outlined),
    ('Audit History', Icons.history),
    ('Settings', Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 1060;
    return DefaultTabController(
      length: _sections.length,
      child: Builder(
        builder: (shellContext) {
          final tabs = DefaultTabController.of(shellContext);
          final content = _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? _errorState()
              : Column(
                  children: [
                    if (_refreshing) const LinearProgressIndicator(),
                    if (_partialErrors.isNotEmpty) _partialErrorBanner(),
                    Expanded(
                      child: TabBarView(
                        physics: desktop
                            ? const NeverScrollableScrollPhysics()
                            : null,
                        children: [
                          Builder(builder: _overviewTab),
                          _organizationsTab(),
                          _usersTab(),
                          _propertiesTab(),
                          _subscriptionsTab(),
                          _trialsTab(),
                          _paymentsTab(),
                          _plansTab(),
                          _revenueTab(),
                          _reportsTab(),
                          _auditTab(),
                          _settingsTab(),
                        ],
                      ),
                    ),
                  ],
                );
          return Scaffold(
            appBar: AppBar(
              backgroundColor: Theme.of(context).colorScheme.surface,
              title: const Text('Ginata Super Admin'),
              actions: [
                IconButton(
                  tooltip: 'Refresh everything',
                  onPressed: _loading || _refreshing ? null : _load,
                  icon: const Icon(Icons.refresh),
                ),
                if (widget.onLogout != null)
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout),
                  ),
              ],
              bottom: desktop
                  ? null
                  : TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        for (final (name, icon) in _sections)
                          Tab(icon: Icon(icon, size: 19), text: name),
                      ],
                    ),
            ),
            body: desktop
                ? Row(
                    children: [
                      _consoleSidebar(tabs),
                      Expanded(child: content),
                    ],
                  )
                : content,
          );
        },
      ),
    );
  }

  Widget _consoleSidebar(TabController tabs) {
    const background = Color(0xFF0D3027);
    const selected = Color(0xFF254E41);
    return SizedBox(
      width: 224,
      child: Material(
        color: background,
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: tabs,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
              children: [
                for (var index = 0; index < _sections.length; index++) ...[
                  if (const {0, 4, 8, 10}.contains(index))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 0, 5),
                      child: Text(
                        switch (index) {
                          0 => 'Workspace',
                          4 => 'Billing',
                          8 => 'Insights',
                          _ => 'System',
                        },
                        style: const TextStyle(
                          color: Color(0xFFB3CFC0),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    dense: true,
                    selected: tabs.index == index,
                    selectedTileColor: selected,
                    textColor: const Color(0xFFD7E8DE),
                    iconColor: const Color(0xFFB3CFC0),
                    selectedColor: Colors.white,
                    leading: Icon(_sections[index].$2, size: 19),
                    title: Text(_sections[index].$1),
                    onTap: () => tabs.animateTo(index),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _partialErrorBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: GinataColors.warningContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: GinataColors.warningOchre.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline,
            size: 16,
            color: GinataColors.warningOchre,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Some admin data could not refresh. ${_partialErrors.join(' · ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                height: 1.4,
                color: GinataColors.warningOchre,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 30, height: 30),
            padding: EdgeInsets.zero,
            onPressed: () => setState(() => _partialErrors = []),
            icon: const Icon(
              Icons.close,
              size: 15,
              color: GinataColors.warningOchre,
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.admin_panel_settings_outlined,
              size: 48,
              color: GinataColors.secondaryOf(context),
            ),
            const SizedBox(height: 12),
            Text(
              'Admin console unavailable',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  // --- Overview -------------------------------------------------------------

  Widget _overviewTab(BuildContext tabContext) {
    final metrics = _metrics ?? {};
    final tabs = DefaultTabController.of(tabContext);
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [GinataColors.primary, Color(0xFF0B4A3C)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings_outlined,
                    color: GinataColors.brassGold,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Platform overview',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${metrics['total_organizations'] ?? 0} organisations · '
                        '${metrics['total_hosts'] ?? 0} hosts · '
                        '${metrics['total_properties'] ?? 0} properties',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () =>
                    DefaultTabController.of(tabContext).animateTo(2),
                icon: const Icon(Icons.people_outline),
                label: const Text('Manage hosts'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    DefaultTabController.of(tabContext).animateTo(1),
                icon: const Icon(Icons.business_outlined),
                label: const Text('Manage organisations'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    DefaultTabController.of(tabContext).animateTo(4),
                icon: const Icon(Icons.card_membership_outlined),
                label: const Text('Manage subscriptions'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Needs attention',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: const Text('Pending payments'),
                  subtitle: Text('${metrics['pending_payments'] ?? 0} pending'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => tabs.animateTo(6),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Trials expiring soon'),
                  subtitle: Text(
                    '${metrics['trials_expiring_soon'] ?? 0} approaching their end date',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => tabs.animateTo(5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Platform metrics',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1050
                  ? 4
                  : constraints.maxWidth >= 650
                  ? 3
                  : 2;
              final width =
                  (constraints.maxWidth - (columns - 1) * 10) / columns;
              final cards = [
                _AdminMetricData(
                  'Verified revenue',
                  GinataFormatters.formatKES(metrics['verified_revenue']),
                  Icons.verified_outlined,
                  GinataColors.successSage,
                  'Collected, successful payments',
                ),
                _AdminMetricData(
                  'Projected MRR',
                  GinataFormatters.formatKES(
                    metrics['projected_monthly_recurring_revenue'],
                  ),
                  Icons.trending_up,
                  GinataColors.brassGold,
                  'Recurring, not collected',
                ),
                _AdminMetricData(
                  'Trials expiring soon',
                  '${metrics['trials_expiring_soon'] ?? 0}',
                  Icons.hourglass_bottom,
                  GinataColors.warningOchre,
                  'Ending within 3 days',
                ),
                _AdminMetricData(
                  'This month',
                  GinataFormatters.formatKES(metrics['monthly_collections']),
                  Icons.calendar_month_outlined,
                  GinataColors.primary,
                  'Subscription collections',
                ),
                _AdminMetricData(
                  'Active organisations',
                  '${metrics['active_organizations'] ?? 0}',
                  Icons.business_outlined,
                  const Color(0xFF1D4ED8),
                  '${metrics['suspended_organizations'] ?? 0} suspended',
                ),
                _AdminMetricData(
                  'Active properties',
                  '${metrics['active_properties'] ?? 0}',
                  Icons.domain_outlined,
                  GinataColors.secondary,
                  '${metrics['total_properties'] ?? 0} total',
                ),
                _AdminMetricData(
                  'Active trials',
                  '${metrics['active_trials'] ?? 0}',
                  Icons.auto_awesome,
                  GinataColors.brassGold,
                  '${metrics['expired_trials'] ?? 0} expired',
                ),
                _AdminMetricData(
                  'Pending payments',
                  '${metrics['pending_payments'] ?? 0}',
                  Icons.pending_actions_outlined,
                  GinataColors.warningOchre,
                  '${metrics['successful_payments'] ?? 0} successful',
                ),
                _AdminMetricData(
                  'Paid subscriptions',
                  '${(int.tryParse('${metrics['active_pro_subscriptions'] ?? 0}') ?? 0) + (int.tryParse('${metrics['active_premium_subscriptions'] ?? 0}') ?? 0)}',
                  Icons.workspace_premium_outlined,
                  GinataColors.primary,
                  '${metrics['active_starter_subscriptions'] ?? 0} on Starter',
                ),
                _AdminMetricData(
                  'Annual collections',
                  GinataFormatters.formatKES(metrics['annual_collections']),
                  Icons.savings_outlined,
                  GinataColors.successSage,
                  'Year to date',
                ),
              ];
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final card in cards)
                    SizedBox(width: width, child: _metricCard(card)),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          _quickActionsCard(),
        ],
      ),
    );
  }

  Widget _metricCard(_AdminMetricData data) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(data.icon, size: 14, color: data.color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              data.value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            data.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              color: GinataColors.textMutedOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickActionsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick actions',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'All platform changes are audit-logged with the acting administrator.',
            style: TextStyle(
              fontSize: 11,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _exportRevenue,
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Export revenue CSV'),
              ),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh metrics'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Organisations --------------------------------------------------------

  Widget _organizationsTab() {
    return RefreshIndicator(
      onRefresh: _reloadOrganizations,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
        children: [
          TextField(
            controller: _orgSearch,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _reloadOrganizations(),
            decoration: InputDecoration(
              labelText: 'Search organisations',
              hintText: 'Name or email',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: IconButton(
                tooltip: 'Search',
                onPressed: _reloadOrganizations,
                icon: const Icon(Icons.arrow_forward, size: 18),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_organizations.isEmpty)
            _emptyCard('No organisations match this search.')
          else
            for (final raw in _organizations)
              _organizationCard(Map<String, dynamic>.from(raw as Map)),
        ],
      ),
    );
  }

  Widget _organizationCard(Map<String, dynamic> org) {
    final active = org['is_active'] == true;
    final plan = '${org['subscription_plan'] ?? 'starter'}';
    final status = '${org['subscription_status'] ?? 'active'}';
    final planColor = plan == 'premium'
        ? GinataColors.brassGold
        : plan == 'pro'
        ? GinataColors.primary
        : GinataColors.secondary;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active
              ? GinataColors.outlineVariantOf(context)
              : GinataColors.alertTerracotta.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: active
                      ? GinataColors.secondaryContainer
                      : GinataColors.errorContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  active ? Icons.business_outlined : Icons.block_outlined,
                  size: 20,
                  color: active
                      ? GinataColors.primary
                      : GinataColors.alertTerracotta,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${org['name'] ?? 'Organisation'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      [
                        '${org['email'] ?? ''}',
                        '${org['city'] ?? ''}',
                        '${org['country'] ?? ''}',
                      ].where((value) => value.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Organisation actions',
                onSelected: (value) => _organizationAction(value, org),
                itemBuilder: (context) => [
                  if (active)
                    const PopupMenuItem(
                      value: 'suspend',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.block_outlined,
                          size: 18,
                          color: GinataColors.alertTerracotta,
                        ),
                        title: Text('Suspend organisation'),
                      ),
                    )
                  else
                    const PopupMenuItem(
                      value: 'reactivate',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.check_circle_outline, size: 18),
                        title: Text('Reactivate organisation'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'change_plan',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.swap_horiz, size: 18),
                      title: Text('Change subscription'),
                    ),
                  ),
                  if (status == 'trialing')
                    const PopupMenuItem(
                      value: 'extend_trial',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.more_time, size: 18),
                        title: Text('Extend trial by 7 days'),
                      ),
                    ),
                  if (status == 'trialing')
                    const PopupMenuItem(
                      value: 'revoke_trial',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.timer_off_outlined, size: 18),
                        title: Text('Revoke trial'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'export',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.download_outlined, size: 18),
                      title: Text('Export organisation data'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(plan.toUpperCase(), planColor),
              _chip(
                status.replaceAll('_', ' '),
                GinataColors.textSecondaryOf(context),
              ),
              _chip('${org['property_count'] ?? 0} properties', null),
              _chip('${org['staff_count'] ?? 0} members', null),
              if (org['trial_ends_at'] != null)
                _chip(
                  'Trial ends ${GinataFormatters.formatDate(DateTime.tryParse('${org['trial_ends_at']}')?.toLocal())}',
                  GinataColors.warningOchre,
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _openBilling('${org['id']}'),
            icon: const Icon(Icons.manage_accounts_outlined, size: 17),
            label: const Text('Manage billing'),
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color? color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? GinataColors.textSecondaryOf(context)).withValues(
          alpha: 0.10,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color ?? GinataColors.textSecondaryOf(context),
        ),
      ),
    );
  }

  Future<void> _organizationAction(
    String action,
    Map<String, dynamic> org,
  ) async {
    final id = '${org['id']}';
    if (action == 'export') {
      try {
        final bytes = await ApiService.downloadAdminOrganizationExport(id);
        if (!mounted) return;
        await saveDocumentToDevice(
          context,
          bytes: bytes,
          fileName: 'ginata_organisation_$id.csv',
          mimeType: 'text/csv',
        );
      } catch (error) {
        _notice(error.toString().replaceAll('Exception: ', ''), error: true);
      }
      return;
    }
    if (action == 'change_plan') {
      await _openBilling(id);
      return;
    }
    if (action == 'extend_trial') {
      try {
        await ApiService.extendAdminTrial(id, days: 7);
        _notice('Trial extended by 7 days.');
        await _load();
      } catch (error) {
        _notice(error.toString().replaceAll('Exception: ', ''), error: true);
      }
      return;
    }
    if (action == 'revoke_trial') {
      try {
        await ApiService.revokeAdminTrial(id);
        _notice('Trial revoked.');
        await _load();
      } catch (error) {
        _notice(error.toString().replaceAll('Exception: ', ''), error: true);
      }
      return;
    }
    final reason = await _reasonDialog(
      action == 'suspend'
          ? 'Suspend ${org['name']}?'
          : 'Reactivate ${org['name']}?',
      action == 'suspend'
          ? 'Every member of this organisation is signed out immediately. Reason is required and audit-logged.'
          : 'Members will be able to sign in again. Reason is required and audit-logged.',
    );
    if (reason == null) return;
    try {
      await ApiService.adminOrganizationAction(id, action, reason);
      _notice(
        action == 'suspend'
            ? 'Organisation suspended.'
            : 'Organisation reactivated.',
      );
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _openBilling(String organizationId) async {
    var changed = false;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AdminBillingWorkspace(
          organizationId: organizationId,
          onChanged: () => changed = true,
        ),
      ),
    );
    if (mounted && changed) await _load();
  }

  Future<String?> _reasonDialog(String title, String explanation) async {
    final reasonController = TextEditingController();
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                explanation,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason (required)',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: GinataColors.primaryOf(context),
                foregroundColor: GinataColors.onPrimaryOf(context),
              ),
              onPressed: () {
                if (reasonController.text.trim().length < 3) {
                  setDialogState(
                    () => error = 'Give a short reason for the audit log.',
                  );
                  return;
                }
                Navigator.pop(ctx, reasonController.text.trim());
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    reasonController.dispose();
    return result;
  }

  // --- Users & staff --------------------------------------------------------

  Widget _usersTab() {
    final query = _userSearch.text.trim().toLowerCase();
    final users = _users
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .where((user) {
          if (query.isEmpty) return true;
          return [
            user['full_name'],
            user['email'],
            user['organization_id'],
            user['organization_name'],
            user['role'],
            user['admin_role'],
          ].any((value) => '${value ?? ''}'.toLowerCase().contains(query));
        })
        .toList();
    return RefreshIndicator(
      onRefresh: _reloadUsers,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Users & staff',
            'Every host account across the platform, including platform administrators.',
            trailing: IconButton(
              tooltip: 'Refresh users',
              onPressed: _reloadUsers,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _userSearch,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Search users',
              hintText: 'Name, email or organisation',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _userSearch.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _userSearch.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close, size: 17),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (users.isEmpty)
            _emptyCard('No users match this search.')
          else ...[
            Text(
              '${users.length} account${users.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final user in users) _userCard(user),
          ],
        ],
      ),
    );
  }

  Widget _userCard(Map<String, dynamic> user) {
    final active = user['is_active'] == true;
    final verified = user['is_verified'] == true;
    final superAdmin = user['is_super_admin'] == true;
    final adminRole = '${user['admin_role'] ?? ''}';
    final role = adminRole.isNotEmpty
        ? adminRole
        : '${user['role'] ?? 'owner'}';
    final orgId = '${user['organization_id'] ?? '—'}';
    final orgName = '${user['organization_name'] ?? ''}'.trim();
    final orgLine = orgName.isEmpty ? 'Org $orgId' : 'Org $orgId · $orgName';
    final orgRole = '${user['role'] ?? 'owner'}'.toUpperCase();
    final joined = GinataFormatters.formatDate(
      DateTime.tryParse('${user['created_at']}')?.toLocal(),
    );
    final lastLogin = user['last_login_at'] == null
        ? ''
        : ' · Last login ${GinataFormatters.formatDate(DateTime.tryParse('${user['last_login_at']}')?.toLocal())}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: superAdmin
              ? GinataColors.brassGold.withValues(alpha: 0.4)
              : GinataColors.outlineVariantOf(context),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: superAdmin
                  ? GinataColors.brassGold.withValues(alpha: 0.14)
                  : GinataColors.secondaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              superAdmin
                  ? Icons.admin_panel_settings_outlined
                  : Icons.person_outline,
              size: 19,
              color: superAdmin ? GinataColors.brassGold : GinataColors.primary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${user['full_name'] ?? 'Unnamed user'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                Text(
                  '${user['email'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  orgLine,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: GinataColors.textMutedOf(context),
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _chip(
                      role.replaceAll('_', ' ').toUpperCase(),
                      superAdmin
                          ? GinataColors.brassGold
                          : GinataColors.secondary,
                    ),
                    _chip('ORG ROLE $orgRole', null),
                    _chip(
                      active ? 'ACTIVE' : 'INACTIVE',
                      active
                          ? GinataColors.successSage
                          : GinataColors.alertTerracotta,
                    ),
                    _chip(
                      verified ? 'VERIFIED' : 'UNVERIFIED',
                      verified
                          ? GinataColors.successSage
                          : GinataColors.warningOchre,
                    ),
                    if (superAdmin)
                      _chip('SUPER ADMIN', GinataColors.brassGold),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Joined $joined$lastLogin',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: GinataColors.textMutedOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Properties -----------------------------------------------------------

  Widget _propertiesTab() {
    final query = _propertySearch.text.trim().toLowerCase();
    final properties = _adminProperties
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .where((property) {
          final matchesStatus =
              _propertyStatus == 'all' ||
              '${property['status'] ?? ''}'.toLowerCase() == _propertyStatus;
          if (!matchesStatus) return false;
          if (query.isEmpty) return true;
          return [
            property['name'],
            property['city'],
            property['organization_id'],
            property['organization_name'],
            property['property_type'],
          ].any((value) => '${value ?? ''}'.toLowerCase().contains(query));
        })
        .toList();
    return RefreshIndicator(
      onRefresh: _reloadAdminProperties,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Platform properties',
            'Every property across organisations for support and oversight.',
            trailing: IconButton(
              tooltip: 'Refresh properties',
              onPressed: _reloadAdminProperties,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final searchField = TextField(
                controller: _propertySearch,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Search properties',
                  hintText: 'Name, city or organisation',
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: _propertySearch.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _propertySearch.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close, size: 17),
                        ),
                ),
              );
              final statusField = DropdownButtonFormField<String>(
                key: ValueKey(_propertyStatus),
                initialValue: _propertyStatus,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All statuses')),
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
                  DropdownMenuItem(value: 'draft', child: Text('Draft')),
                  DropdownMenuItem(
                    value: 'maintenance',
                    child: Text('Maintenance'),
                  ),
                  DropdownMenuItem(value: 'archived', child: Text('Archived')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _propertyStatus = value);
                },
              );
              if (constraints.maxWidth >= 640) {
                return Row(
                  children: [
                    Expanded(child: searchField),
                    const SizedBox(width: 10),
                    SizedBox(width: 240, child: statusField),
                  ],
                );
              }
              return Column(
                children: [
                  searchField,
                  const SizedBox(height: 10),
                  statusField,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (properties.isEmpty)
            _emptyCard('No properties match these filters.')
          else ...[
            Text(
              '${properties.length} propert${properties.length == 1 ? 'y' : 'ies'}',
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final property in properties) _propertyCard(property),
          ],
        ],
      ),
    );
  }

  Widget _propertyCard(Map<String, dynamic> property) {
    final status = '${property['status'] ?? 'unknown'}';
    final statusColor = status == 'active'
        ? GinataColors.successSage
        : status == 'inactive' || status == 'maintenance'
        ? GinataColors.warningOchre
        : GinataColors.secondary;
    final orgId = '${property['organization_id'] ?? '—'}';
    final orgName = '${property['organization_name'] ?? ''}'.trim();
    final orgLine = orgName.isEmpty ? 'Org $orgId' : 'Org $orgId · $orgName';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.home_work_outlined,
                  size: 19,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${property['name'] ?? 'Property'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      [
                        '${property['city'] ?? ''}',
                        '${property['country'] ?? ''}',
                      ].where((value) => value.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              _chip(status.toUpperCase(), statusColor),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            orgLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: GinataColors.textMutedOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _miniFact('Type', '${property['property_type'] ?? '—'}'),
              _miniFact(
                'Created',
                GinataFormatters.formatDate(
                  DateTime.tryParse('${property['created_at']}')?.toLocal(),
                ),
              ),
              _miniFact('Bedrooms', '${property['bedrooms'] ?? '—'}'),
              _miniFact(
                'Nightly rate',
                GinataFormatters.formatKES(property['default_nightly_rate']),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Subscriptions & trials -----------------------------------------------

  Widget _subscriptionsTab() {
    final subscriptions = _subscriptions
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .where((entry) {
          final query = _subscriptionSearch.trim().toLowerCase();
          return (_subscriptionStatus == 'all' ||
                  entry['status'] == _subscriptionStatus ||
                  (_subscriptionStatus == 'cancelled' &&
                      entry['status'] == 'canceled')) &&
              '${entry['organization_name']} ${entry['plan']} ${entry['organization_id']}'
                  .toLowerCase()
                  .contains(query);
        })
        .toList();
    return RefreshIndicator(
      onRefresh: _reloadSubscriptions,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Subscriptions',
            'Billing state for every organisation. Trial changes are audit-logged.',
            trailing: IconButton(
              tooltip: 'Refresh subscriptions',
              onPressed: _reloadSubscriptions,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: _subscriptionSearch,
            onChanged: (value) => setState(() => _subscriptionSearch = value),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search by organisation or plan',
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (value, label) in const [
                ('all', 'All'),
                ('active', 'Active'),
                ('trialing', 'Trial'),
                ('past_due', 'Past due'),
                ('cancelled', 'Cancelled'),
              ])
                FilterChip(
                  selected: _subscriptionStatus == value,
                  label: Text(label),
                  onSelected: (_) =>
                      setState(() => _subscriptionStatus = value),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (subscriptions.isEmpty)
            _emptyCard('No subscriptions match these filters.')
          else ...[
            Text(
              '${subscriptions.length} subscription${subscriptions.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final subscription in subscriptions)
              _subscriptionCard(subscription),
          ],
        ],
      ),
    );
  }

  Widget _subscriptionCard(
    Map<String, dynamic> subscription, {
    bool trialFocus = false,
  }) {
    final orgId =
        '${subscription['organization_id'] ?? subscription['id'] ?? '—'}';
    final name = '${subscription['organization_name'] ?? ''}'.trim();
    final plan = '${subscription['plan'] ?? 'starter'}';
    final status = '${subscription['status'] ?? 'unknown'}';
    final statusColor = _subscriptionStatusColor(status);
    final planColor = plan == 'premium'
        ? GinataColors.brassGold
        : plan == 'pro'
        ? GinataColors.primary
        : GinataColors.secondary;
    final note = '${subscription['note'] ?? ''}'.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: status == 'trialing'
              ? GinataColors.brassGold.withValues(alpha: 0.35)
              : GinataColors.outlineVariantOf(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? orgId : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      'Org $orgId',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              _chip(plan.toUpperCase(), planColor),
              const SizedBox(width: 6),
              _chip(status.replaceAll('_', ' ').toUpperCase(), statusColor),
            ],
          ),
          if (trialFocus) ...[
            const SizedBox(height: 7),
            Text(
              _trialDaysLeft(subscription['trial_ends_at']),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _miniFact(
                'Billing cycle',
                '${subscription['billing_cycle'] ?? 'Not reported'}',
              ),
              _miniFact(
                'Trial ends',
                GinataFormatters.formatDate(
                  DateTime.tryParse(
                    '${subscription['trial_ends_at'] ?? ''}',
                  )?.toLocal(),
                ),
              ),
              _miniFact(
                'Period ends',
                GinataFormatters.formatDate(
                  DateTime.tryParse(
                    '${subscription['current_period_end'] ?? ''}',
                  )?.toLocal(),
                ),
              ),
              _miniFact('Properties', '${subscription['property_count'] ?? 0}'),
            ],
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontStyle: FontStyle.italic,
                color: GinataColors.textMutedOf(context),
              ),
            ),
          ],
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!trialFocus)
                FilledButton.tonalIcon(
                  onPressed: () =>
                      _openBilling('${subscription['organization_id']}'),
                  icon: const Icon(Icons.manage_accounts_outlined, size: 16),
                  label: const Text('Manage billing'),
                ),
              if (status == 'trialing')
                OutlinedButton.icon(
                  onPressed: () => _extendTrial(subscription),
                  icon: const Icon(Icons.more_time, size: 16),
                  label: const Text('Extend trial +7 days'),
                ),
              if (status == 'trialing')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GinataColors.alertTerracotta,
                    side: const BorderSide(color: GinataColors.alertTerracotta),
                  ),
                  onPressed: () => _revokeTrial(subscription),
                  icon: const Icon(Icons.timer_off_outlined, size: 16),
                  label: const Text('Revoke trial'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Color _subscriptionStatusColor(String status) {
    return switch (status) {
      'active' => GinataColors.successSage,
      'trialing' => GinataColors.brassGold,
      'past_due' => GinataColors.warningOchre,
      'cancelled' || 'canceled' || 'expired' => GinataColors.alertTerracotta,
      _ => GinataColors.secondary,
    };
  }

  String _trialDaysLeft(dynamic trialEndsAt) {
    final end = DateTime.tryParse('${trialEndsAt ?? ''}')?.toLocal();
    if (end == null) return 'No trial end date on record';
    final difference = end.difference(DateTime.now());
    if (difference.isNegative) {
      final days = difference.inDays.abs();
      return days == 0
          ? 'Trial expired today'
          : 'Trial expired $days day${days == 1 ? '' : 's'} ago';
    }
    if (difference.inHours < 24) {
      return 'Trial ends in ${difference.inHours + 1}h';
    }
    final days = difference.inDays + 1;
    return '$days day${days == 1 ? '' : 's'} left';
  }

  Widget _trialsTab() {
    final metrics = _metrics ?? {};
    final trials =
        _subscriptions
            .whereType<Map>()
            .map((raw) => Map<String, dynamic>.from(raw))
            .where((subscription) => '${subscription['status']}' == 'trialing')
            .toList()
          ..sort((a, b) {
            final aEnd = DateTime.tryParse('${a['trial_ends_at'] ?? ''}');
            final bEnd = DateTime.tryParse('${b['trial_ends_at'] ?? ''}');
            if (aEnd == null && bEnd == null) return 0;
            if (aEnd == null) return 1;
            if (bEnd == null) return -1;
            return aEnd.compareTo(bEnd);
          });
    return RefreshIndicator(
      onRefresh: _reloadSubscriptions,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Trial watchlist',
            'Organisations currently trialing. “Ending soon” means the trial ends within 3 days.',
            trailing: IconButton(
              tooltip: 'Refresh trials',
              onPressed: _reloadSubscriptions,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth >= 620
                  ? (constraints.maxWidth - 10) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      _AdminMetricData(
                        'Trials expiring soon',
                        '${metrics['trials_expiring_soon'] ?? 0}',
                        Icons.hourglass_bottom,
                        GinataColors.warningOchre,
                        'Ending within 3 days',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _metricCard(
                      _AdminMetricData(
                        'Active trials',
                        '${metrics['active_trials'] ?? trials.length}',
                        Icons.auto_awesome,
                        GinataColors.brassGold,
                        '${metrics['expired_trials'] ?? 0} expired',
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          if (trials.isEmpty)
            _emptyCard('No trial subscriptions right now.')
          else ...[
            Text(
              '${trials.length} trial${trials.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final trial in trials)
              _subscriptionCard(trial, trialFocus: true),
          ],
        ],
      ),
    );
  }

  Future<void> _extendTrial(Map<String, dynamic> subscription) async {
    final orgId = '${subscription['organization_id'] ?? subscription['id']}';
    final name = '${subscription['organization_name'] ?? ''}'.trim();
    final label = name.isEmpty ? orgId : name;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Extend trial for $label?'),
        content: const Text(
          'This adds 7 days to the trial. If the trial has already ended, '
          'the extension starts from today. The organisation is placed on the '
          'Pro plan while trialing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Extend +7 days'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.extendAdminTrial(orgId, days: 7);
      _notice('Trial extended by 7 days for $label.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _revokeTrial(Map<String, dynamic> subscription) async {
    final orgId = '${subscription['organization_id'] ?? subscription['id']}';
    final name = '${subscription['organization_name'] ?? ''}'.trim();
    final label = name.isEmpty ? orgId : name;
    final reason = await _reasonDialog(
      'Revoke trial for $label?',
      'The trial ends immediately and the organisation moves to the Starter '
          'plan. The reason is required and audit-logged.',
    );
    if (reason == null) return;
    try {
      await ApiService.adminOrganizationAction(orgId, 'revoke_trial', reason);
      _notice('Trial revoked for $label.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Widget _sectionHeader(String title, String subtitle, {Widget? trailing}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  // --- Manual payments ------------------------------------------------------

  Widget _paymentsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          Text(
            'Manual M-Pesa receipts',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Verify submitted receipt codes against your M-Pesa statement before approving. '
            'Approval activates the plan immediately.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          if (_manualPayments.isEmpty)
            _emptyCard('No manual payments are awaiting review.')
          else
            for (final raw in _manualPayments)
              _manualPaymentCard(Map<String, dynamic>.from(raw as Map)),
        ],
      ),
    );
  }

  Widget _manualPaymentCard(Map<String, dynamic> payment) {
    final amount = num.tryParse('${payment['amount'] ?? 0}') ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${payment['organization_name'] ?? 'Organisation'}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      '${payment['plan'] ?? ''} · ${payment['billing_period'] ?? ''} · '
                      '${GinataFormatters.formatKES(amount)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              _chip(
                '${payment['status'] ?? 'pending'}',
                GinataColors.warningOchre,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _miniFact(
                'Receipt code',
                '${payment['submitted_receipt_reference'] ?? '—'}',
              ),
              _miniFact('Phone', '${payment['phone_number'] ?? '—'}'),
              _miniFact('Submitted by', '${payment['host_email'] ?? '—'}'),
              _miniFact(
                'Submitted',
                GinataFormatters.formatDate(
                  DateTime.tryParse('${payment['created_at']}')?.toLocal(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.successSage,
                ),
                onPressed: () => _verifyPayment(payment, 'approve'),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Approve'),
              ),
              OutlinedButton.icon(
                onPressed: () => _verifyPayment(payment, 'needs_info'),
                icon: const Icon(Icons.help_outline, size: 16),
                label: const Text('Needs info'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: GinataColors.alertTerracotta,
                  side: const BorderSide(color: GinataColors.alertTerracotta),
                ),
                onPressed: () => _verifyPayment(payment, 'reject'),
                icon: const Icon(Icons.close, size: 16),
                label: const Text('Reject'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniFact(String label, String value) {
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: GinataColors.textMutedOf(context),
            ),
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: GinataColors.textPrimaryOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyPayment(
    Map<String, dynamic> payment,
    String decision,
  ) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) =>
          _VerifyPaymentDialog(decision: decision, payment: payment),
    );
    if (result == null) return;
    try {
      final response = await ApiService.verifyAdminManualPayment(
        '${payment['id']}',
        decision: decision,
        reason: '${result['reason']}',
        approvedAmount: result['amount'] as num?,
      );
      _notice('${response['message'] ?? 'Payment updated.'}');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  // --- Plans ----------------------------------------------------------------

  Widget _plansTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Subscription plans',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primaryOf(context),
                  foregroundColor: GinataColors.onPrimaryOf(context),
                ),
                onPressed: _createPlan,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('New plan'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Frontend plan views load these values from the database. Changes '
            'affect new checkout quotes immediately.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          if (_plans.isEmpty)
            _emptyCard('No plans configured.')
          else
            for (final raw in _plans)
              _planCard(Map<String, dynamic>.from(raw as Map)),
        ],
      ),
    );
  }

  Widget _planCard(Map<String, dynamic> plan) {
    final available = plan['is_available'] != false;
    final features = Map<String, dynamic>.from(
      (plan['features'] as Map?) ?? const {},
    );
    final enabled = _featureLabels.entries
        .where((entry) => features[entry.key] == true)
        .map((entry) => entry.value)
        .toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: available
              ? GinataColors.outlineVariantOf(context)
              : GinataColors.warningOchre.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${plan['name'] ?? plan['id']}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      '${plan['id']} · ${GinataFormatters.formatKES(plan['monthly_price_kes'])}/mo · '
                      '${GinataFormatters.formatKES(plan['annual_price_kes'])}/yr',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (!available)
                _chip('HIDDEN', GinataColors.warningOchre)
              else
                _chip('LIVE', GinataColors.successSage),
              PopupMenuButton<String>(
                tooltip: 'Plan options',
                onSelected: (value) {
                  if (value == 'edit') _editPlan(plan);
                  if (value == 'delete') _deletePlan(plan);
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined, size: 18),
                      title: Text('Edit plan'),
                    ),
                  ),
                  if ('${plan['id']}' != 'starter')
                    const PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: GinataColors.alertTerracotta,
                        ),
                        title: Text(
                          'Delete plan',
                          style: TextStyle(color: GinataColors.alertTerracotta),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if ('${plan['description'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${plan['description']}',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(
                plan['max_properties'] == null
                    ? 'Unlimited properties'
                    : '${plan['max_properties']} properties',
                null,
              ),
              _chip('${plan['storage_limit_mb'] ?? 0} MB', null),
              for (final feature in enabled) _chip(feature, null),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editPlan(Map<String, dynamic> plan) async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _PlanDialog(plan: plan),
    );
    if (updated == null) return;
    try {
      await ApiService.updateAdminPlan('${plan['id']}', updated);
      _notice('Plan updated.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _createPlan() async {
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _PlanDialog(plan: null),
    );
    if (created == null) return;
    try {
      await ApiService.createAdminPlan(created);
      _notice('Plan created.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _deletePlan(Map<String, dynamic> plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${plan['name']}?'),
        content: const Text(
          'Plans in use cannot be deleted. Hiding a plan stops new sign-ups '
          'without affecting existing subscribers.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.alertTerracotta,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.deleteAdminPlan('${plan['id']}');
      _notice('Plan deleted.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  // --- Reports --------------------------------------------------------------

  Widget _reportsTab() {
    final reports = _reports ?? {};
    final revenue = _revenue ?? {};
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          Text(
            'Platform reports',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Generated ${GinataFormatters.formatDate(DateTime.tryParse('${reports['generated_at']}')?.toLocal())}',
            style: TextStyle(
              fontSize: 11,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          _reportRow(
            'Revenue (30 days)',
            GinataFormatters.formatKES(reports['revenue_last_30_days']),
          ),
          _reportRow(
            'New organisations (30 days)',
            '${reports['new_organisations_last_30_days'] ?? 0}',
          ),
          _reportRow(
            'Trials ending in 3 days',
            '${reports['trials_ending_in_3_days'] ?? 0}',
          ),
          _reportRow(
            'Subscriptions expiring in 7 days',
            '${reports['subscriptions_expiring_in_7_days'] ?? 0}',
          ),
          _reportRow(
            'Manual payments awaiting review',
            '${reports['manual_payments_awaiting_review'] ?? 0}',
          ),
          const SizedBox(height: 16),
          _breakdownCard(
            'Subscriptions by plan',
            ((reports['subscriptions_by_plan'] as List?) ?? const [])
                .map((raw) => Map<String, dynamic>.from(raw as Map))
                .map(
                  (row) =>
                      '${row['plan']} · ${row['status']} · ${row['count']}',
                )
                .toList(),
          ),
          const SizedBox(height: 10),
          _breakdownCard(
            'Properties by status',
            ((reports['properties_by_status'] as List?) ?? const [])
                .map((raw) => Map<String, dynamic>.from(raw as Map))
                .map((row) => '${row['status']} · ${row['count']}')
                .toList(),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GinataColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GinataColors.outlineVariantOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Revenue ledger',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${revenue['payment_count'] ?? 0} successful payments · '
                  'average ${GinataFormatters.formatKES(revenue['average_payment'])}',
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                for (final raw in ((revenue['by_plan'] as List?) ?? const []))
                  if (raw is Map)
                    _reportRow(
                      '${raw['plan']} (${raw['count']})',
                      GinataFormatters.formatKES(raw['amount']),
                    ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _exportRevenue,
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('Export revenue CSV'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _breakdownCard(String title, List<String> rows) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            Text(
              'No data yet.',
              style: TextStyle(
                fontSize: 11,
                color: GinataColors.textMutedOf(context),
              ),
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  row,
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _exportRevenue() async {
    try {
      final bytes = await ApiService.downloadAdminRevenueCsv();
      if (!mounted) return;
      await saveDocumentToDevice(
        context,
        bytes: bytes,
        fileName:
            'ginata_revenue_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        mimeType: 'text/csv',
      );
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  // --- Revenue --------------------------------------------------------------

  Widget _revenueTab() {
    final metrics = _metrics ?? {};
    final revenue = _revenue ?? {};
    final verified = revenue['total_revenue'] ?? metrics['verified_revenue'];
    final projected = metrics['projected_monthly_recurring_revenue'];
    final planRows = ((revenue['by_plan'] as List?) ?? const [])
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .toList();
    final periodRows = ((revenue['by_billing_period'] as List?) ?? const [])
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .toList();
    final monthRows = ((revenue['by_month'] as List?) ?? const [])
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .toList();
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Revenue & collections',
            'Verified collections are money actually received. Projected MRR '
                'is the expected monthly value of active paid subscriptions and is '
                'not collected cash.',
            trailing: IconButton(
              tooltip: 'Refresh revenue',
              onPressed: _load,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 620;
              final width = wide
                  ? (constraints.maxWidth - 10) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: width,
                    child: _moneyPanel(
                      label: 'Verified collections',
                      value: GinataFormatters.formatKES(verified),
                      caption:
                          '${revenue['payment_count'] ?? 0} successful payments · '
                          'average ${GinataFormatters.formatKES(revenue['average_payment'])}',
                      icon: Icons.verified_outlined,
                      color: GinataColors.successSage,
                    ),
                  ),
                  SizedBox(
                    width: width,
                    child: _moneyPanel(
                      label: 'Projected monthly recurring revenue',
                      value: GinataFormatters.formatKES(projected),
                      caption:
                          'Active Pro & Premium subscriptions · not collected cash',
                      icon: Icons.trending_up,
                      color: GinataColors.brassGold,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GinataColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GinataColors.outlineVariantOf(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Collections snapshot',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                _reportRow(
                  'Verified revenue (all time)',
                  GinataFormatters.formatKES(metrics['verified_revenue']),
                ),
                _reportRow(
                  'This month',
                  GinataFormatters.formatKES(metrics['monthly_collections']),
                ),
                _reportRow(
                  'Year to date',
                  GinataFormatters.formatKES(metrics['annual_collections']),
                ),
                _reportRow(
                  'Projected MRR',
                  GinataFormatters.formatKES(projected),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _breakdownCard(
            'Collected by plan',
            planRows
                .map((row) => '${row['plan']} · ${row['count']} payments')
                .toList(),
          ),
          const SizedBox(height: 8),
          _breakdownCard(
            'Collected by billing period',
            periodRows
                .map(
                  (row) =>
                      '${row['billing_period']} · ${row['count']} payments',
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          _breakdownCard(
            'Collected by month',
            monthRows
                .map((row) => '${row['month']} · ${row['count']} payments')
                .toList(),
          ),
          const SizedBox(height: 8),
          _breakdownCard(
            'Revenue by plan (KES)',
            planRows
                .map(
                  (row) =>
                      '${row['plan']} · ${GinataFormatters.formatKES(row['amount'])}',
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _exportRevenue,
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Download revenue CSV'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _moneyPanel({
    required String label,
    required String value,
    required String caption,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            style: TextStyle(
              fontSize: 10,
              height: 1.4,
              color: GinataColors.textMutedOf(context),
            ),
          ),
        ],
      ),
    );
  }

  // --- Audit history --------------------------------------------------------

  Widget _auditTab() {
    final query = _auditOrgFilter.text.trim().toLowerCase();
    final logs = _auditLogs
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .where((log) {
          if (query.isEmpty) return true;
          return [
            log['organization_id'],
            log['entity_id'],
            log['entity_type'],
            log['actor_name'],
            log['action'],
          ].any((value) => '${value ?? ''}'.toLowerCase().contains(query));
        })
        .toList();
    return RefreshIndicator(
      onRefresh: _reloadAuditLogs,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          _sectionHeader(
            'Audit history',
            'Recent platform changes and administrator actions, newest first.',
            trailing: IconButton(
              tooltip: 'Refresh audit history',
              onPressed: _reloadAuditLogs,
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _auditOrgFilter,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Filter audit history',
              hintText: 'Organisation ID, actor or action',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: _auditOrgFilter.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear filter',
                      onPressed: () {
                        _auditOrgFilter.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close, size: 17),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (logs.isEmpty)
            _emptyCard('No audit events match this filter.')
          else ...[
            Text(
              '${logs.length} event${logs.length == 1 ? '' : 's'}',
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 8),
            for (final log in logs) _auditCard(log),
          ],
        ],
      ),
    );
  }

  Widget _auditCard(Map<String, dynamic> log) {
    final details = log['details'];
    final detailText = details is String
        ? details
        : details == null
        ? ''
        : jsonEncode(details);
    final action = '${log['action'] ?? 'event'}';
    final entityType = '${log['entity_type'] ?? 'entity'}';
    final entityId = '${log['entity_id'] ?? '—'}';
    final actorName = '${log['actor_name'] ?? ''}'.trim();
    final actorLine =
        'Actor: ${actorName.isEmpty ? '—' : actorName} · '
        'Org: ${log['organization_id'] ?? '—'}';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.history,
                  size: 17,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      action.replaceAll('_', ' ').toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    Text(
                      '$entityType · $entityId',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                GinataFormatters.formatDate(
                  DateTime.tryParse('${log['created_at']}')?.toLocal(),
                ),
                style: TextStyle(
                  fontSize: 9.5,
                  color: GinataColors.textMutedOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            actorLine,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          if (detailText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: GinataColors.surfaceSubduedOf(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                detailText,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  height: 1.4,
                  color: GinataColors.textMutedOf(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // --- Settings -------------------------------------------------------------

  Widget _settingsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primaryOf(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'System settings',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primaryOf(context),
                  foregroundColor: GinataColors.onPrimaryOf(context),
                ),
                onPressed: _addSetting,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Values may be text, numbers, booleans or JSON. Changes are audit-logged.',
            style: TextStyle(
              fontSize: 11.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          if (_settings.isEmpty)
            _emptyCard('No custom system settings.')
          else
            for (final raw in _settings)
              _settingCard(Map<String, dynamic>.from(raw as Map)),
        ],
      ),
    );
  }

  Widget _settingCard(Map<String, dynamic> setting) {
    final value = setting['value'];
    final display = value is String ? value : jsonEncode(value);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${setting['key']}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  display,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                if ('${setting['description'] ?? ''}'.isNotEmpty)
                  Text(
                    '${setting['description']}',
                    style: TextStyle(
                      fontSize: 9.5,
                      color: GinataColors.textMutedOf(context),
                    ),
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Setting options',
            onSelected: (value) {
              if (value == 'edit') _editSetting(setting);
              if (value == 'delete') _deleteSetting(setting);
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.edit_outlined, size: 18),
                  title: Text('Edit setting'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: GinataColors.alertTerracotta,
                  ),
                  title: Text(
                    'Delete setting',
                    style: TextStyle(color: GinataColors.alertTerracotta),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _addSetting() async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => const _SettingDialog(setting: null),
    );
    if (result == null) return;
    try {
      await ApiService.updateAdminSetting(
        '${result['key']}',
        result['value'],
        description: '${result['description'] ?? ''}',
      );
      _notice('Setting saved.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _editSetting(Map<String, dynamic> setting) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _SettingDialog(setting: setting),
    );
    if (result == null) return;
    try {
      await ApiService.updateAdminSetting(
        '${setting['key']}',
        result['value'],
        description: '${result['description'] ?? ''}',
      );
      _notice('Setting saved.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _deleteSetting(Map<String, dynamic> setting) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${setting['key']}?'),
        content: const Text('The setting will be removed from the platform.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.alertTerracotta,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ApiService.deleteAdminSetting('${setting['key']}');
      _notice('Setting deleted.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Widget _emptyCard(String message) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: TextStyle(
          fontSize: 12,
          color: GinataColors.textSecondaryOf(context),
        ),
      ),
    );
  }
}

class _AdminLoadResult {
  final dynamic value;
  final String? error;

  const _AdminLoadResult({this.value, this.error});
}

class _AdminMetricData {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String caption;

  const _AdminMetricData(
    this.label,
    this.value,
    this.icon,
    this.color,
    this.caption,
  );
}

class _VerifyPaymentDialog extends StatefulWidget {
  final String decision;
  final Map<String, dynamic> payment;

  const _VerifyPaymentDialog({required this.decision, required this.payment});

  @override
  State<_VerifyPaymentDialog> createState() => _VerifyPaymentDialogState();
}

class _VerifyPaymentDialogState extends State<_VerifyPaymentDialog> {
  final _reason = TextEditingController();
  final _amount = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final decision = widget.decision;
    if (decision == 'approve') {
      _reason.text = 'Receipt confirmed against M-Pesa statement.';
      _amount.text = '${widget.payment['amount'] ?? ''}';
    } else if (decision == 'needs_info') {
      _reason.text = 'Please confirm the receipt code and payment date.';
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (widget.decision) {
      'approve' => 'Approve payment',
      'reject' => 'Reject payment',
      _ => 'Request more information',
    };
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.payment['organization_name'] ?? ''} · '
                '${widget.payment['plan'] ?? ''} · '
                'receipt ${widget.payment['submitted_receipt_reference'] ?? '—'}',
                style: TextStyle(
                  fontSize: 11.5,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 12),
              if (widget.decision == 'approve')
                TextField(
                  controller: _amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Approved amount (KES)',
                    helperText:
                        'Adjust only if the receipt shows a different amount.',
                  ),
                ),
              if (widget.decision == 'approve') const SizedBox(height: 10),
              TextField(
                controller: _reason,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason / message to host',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: widget.decision == 'reject'
                ? GinataColors.alertTerracotta
                : GinataColors.primaryOf(context),
            foregroundColor: widget.decision == 'reject'
                ? Colors.white
                : GinataColors.onPrimaryOf(context),
          ),
          onPressed: () {
            if (_reason.text.trim().length < 3) {
              setState(() => _error = 'A short reason is required.');
              return;
            }
            num? amount;
            if (widget.decision == 'approve') {
              amount = num.tryParse(_amount.text.trim());
              if (amount == null || amount <= 0) {
                setState(() => _error = 'Enter a valid approved amount.');
                return;
              }
            }
            Navigator.pop(context, {
              'reason': _reason.text.trim(),
              'amount': amount,
            });
          },
          child: Text(
            widget.decision == 'approve'
                ? 'Approve & activate'
                : widget.decision == 'reject'
                ? 'Reject payment'
                : 'Request information',
          ),
        ),
      ],
    );
  }
}

class _PlanDialog extends StatefulWidget {
  final Map<String, dynamic>? plan;

  const _PlanDialog({required this.plan});

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  late final TextEditingController _id;
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _monthly;
  late final TextEditingController _annual;
  late final TextEditingController _maxProperties;
  late final TextEditingController _storage;
  late final TextEditingController _sortOrder;
  late final Set<String> _features;
  late bool _available;
  String? _error;

  @override
  void initState() {
    super.initState();
    final plan = widget.plan;
    _id = TextEditingController(text: '${plan?['id'] ?? ''}');
    _name = TextEditingController(text: '${plan?['name'] ?? ''}');
    _description = TextEditingController(text: '${plan?['description'] ?? ''}');
    _monthly = TextEditingController(
      text: plan == null ? '0' : '${plan['monthly_price_kes'] ?? 0}',
    );
    _annual = TextEditingController(
      text: plan == null ? '0' : '${plan['annual_price_kes'] ?? 0}',
    );
    _maxProperties = TextEditingController(
      text: plan?['max_properties']?.toString() ?? '',
    );
    _storage = TextEditingController(
      text: '${plan?['storage_limit_mb'] ?? 100}',
    );
    _sortOrder = TextEditingController(text: '${plan?['sort_order'] ?? 100}');
    final features = Map<String, dynamic>.from(
      (plan?['features'] as Map?) ?? const {},
    );
    _features = _featureLabels.keys
        .where((key) => features[key] == true)
        .toSet();
    _available = plan?['is_available'] != false;
  }

  @override
  void dispose() {
    for (final controller in [
      _id,
      _name,
      _description,
      _monthly,
      _annual,
      _maxProperties,
      _storage,
      _sortOrder,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.plan == null;
    return AlertDialog(
      title: Text(creating ? 'Create plan' : 'Edit ${_name.text}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (creating) ...[
                TextField(
                  controller: _id,
                  decoration: const InputDecoration(
                    labelText: 'Plan ID',
                    hintText: 'e.g. premium_plus',
                    helperText: 'Lowercase letters, numbers and underscores.',
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Display name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _monthly,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Monthly price (KES)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _annual,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Annual price (KES)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _maxProperties,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Max properties',
                        hintText: 'Blank = unlimited',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _storage,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Storage (MB)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _sortOrder,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Order'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _available,
                title: const Text(
                  'Visible to hosts',
                  style: TextStyle(fontSize: 12),
                ),
                subtitle: const Text(
                  'Hidden plans remain on existing subscriptions.',
                  style: TextStyle(fontSize: 10.5),
                ),
                onChanged: (value) => setState(() => _available = value),
              ),
              const SizedBox(height: 4),
              Text(
                'Entitlements',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              for (final entry in _featureLabels.entries)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _features.contains(entry.key),
                  title: Text(
                    entry.value,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onChanged: (checked) {
                    setState(() {
                      if (checked == true) {
                        _features.add(entry.key);
                      } else {
                        _features.remove(entry.key);
                      }
                    });
                  },
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: GinataColors.primaryOf(context),
            foregroundColor: GinataColors.onPrimaryOf(context),
          ),
          onPressed: () {
            if (creating &&
                !RegExp(r'^[a-z][a-z0-9_]{1,29}$').hasMatch(_id.text.trim())) {
              setState(
                () => _error =
                    'Plan ID must start with a letter and use lowercase letters, numbers or underscores.',
              );
              return;
            }
            if (_name.text.trim().isEmpty) {
              setState(() => _error = 'Enter a display name.');
              return;
            }
            final monthly = num.tryParse(_monthly.text.trim());
            final annual = num.tryParse(_annual.text.trim());
            final storage = int.tryParse(_storage.text.trim());
            if (monthly == null || annual == null) {
              setState(() => _error = 'Enter valid monthly and annual prices.');
              return;
            }
            if (storage == null || storage <= 0) {
              setState(() => _error = 'Enter a valid storage limit.');
              return;
            }
            Navigator.pop(context, {
              if (creating) 'id': _id.text.trim().toLowerCase(),
              'name': _name.text.trim(),
              'description': _description.text.trim(),
              'monthly_price_kes': monthly,
              'annual_price_kes': annual,
              'max_properties': int.tryParse(_maxProperties.text.trim()),
              'storage_limit_mb': storage,
              'sort_order': int.tryParse(_sortOrder.text.trim()) ?? 100,
              'is_available': _available,
              'features': {
                for (final key in _features) key: true,
                for (final key in _featureLabels.keys)
                  if (!_features.contains(key)) key: false,
              },
            });
          },
          child: Text(creating ? 'Create plan' : 'Save plan'),
        ),
      ],
    );
  }
}

class _SettingDialog extends StatefulWidget {
  final Map<String, dynamic>? setting;

  const _SettingDialog({required this.setting});

  @override
  State<_SettingDialog> createState() => _SettingDialogState();
}

class _SettingDialogState extends State<_SettingDialog> {
  late final TextEditingController _key;
  late final TextEditingController _value;
  late final TextEditingController _description;
  String? _error;

  @override
  void initState() {
    super.initState();
    final setting = widget.setting;
    _key = TextEditingController(text: '${setting?['key'] ?? ''}');
    final value = setting?['value'];
    _value = TextEditingController(
      text: setting == null
          ? ''
          : (value is String ? value : jsonEncode(value)),
    );
    _description = TextEditingController(
      text: '${setting?['description'] ?? ''}',
    );
  }

  @override
  void dispose() {
    _key.dispose();
    _value.dispose();
    _description.dispose();
    super.dispose();
  }

  Object? _parseValue() {
    final text = _value.text.trim();
    if (text.isEmpty) return '';
    if (text == 'true') return true;
    if (text == 'false') return false;
    final number = num.tryParse(text);
    if (number != null) return number;
    try {
      return jsonDecode(text);
    } catch (_) {
      return text;
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.setting != null;
    return AlertDialog(
      title: Text(editing ? 'Edit setting' : 'Add setting'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _key,
                enabled: !editing,
                decoration: const InputDecoration(
                  labelText: 'Key',
                  hintText: 'e.g. support_email',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _value,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Value',
                  hintText: 'Text, number, true/false or JSON',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: GinataColors.primaryOf(context),
            foregroundColor: GinataColors.onPrimaryOf(context),
          ),
          onPressed: () {
            if (_key.text.trim().isEmpty) {
              setState(() => _error = 'Enter a setting key.');
              return;
            }
            Navigator.pop(context, {
              'key': _key.text.trim(),
              'value': _parseValue(),
              'description': _description.text.trim(),
            });
          },
          child: Text(editing ? 'Save setting' : 'Add setting'),
        ),
      ],
    );
  }
}
