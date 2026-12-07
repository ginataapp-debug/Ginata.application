import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../widgets/pdf_viewer.dart';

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
  const AdminDashboardScreen({super.key});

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
  final _orgSearch = TextEditingController();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _orgSearch.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        ApiService.fetchAdminDashboard(),
        ApiService.fetchAdminReports(),
        ApiService.fetchAdminRevenue(),
        ApiService.fetchAdminOrganizations(search: _orgSearch.text.trim()),
        ApiService.fetchAdminManualPayments(),
        ApiService.fetchAdminPlans(),
        ApiService.fetchAdminSettings(),
      ]);
      if (!mounted) return;
      setState(() {
        _metrics = Map<String, dynamic>.from(results[0] as Map);
        _reports = Map<String, dynamic>.from(results[1] as Map);
        _revenue = Map<String, dynamic>.from(results[2] as Map);
        _organizations = results[3] as List<dynamic>;
        _manualPayments = results[4] as List<dynamic>;
        _plans = results[5] as List<dynamic>;
        _settings = results[6] as List<dynamic>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        backgroundColor: GinataColors.background,
        appBar: AppBar(
          title: const Text('Ginata Super Admin'),
          actions: [
            IconButton(
              tooltip: 'Refresh everything',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: GinataColors.primary,
            unselectedLabelColor: GinataColors.textSecondary,
            indicatorColor: GinataColors.primary,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Organisations'),
              Tab(text: 'Payments'),
              Tab(text: 'Plans'),
              Tab(text: 'Reports'),
              Tab(text: 'Settings'),
            ],
          ),
        ),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: GinataColors.primary),
              )
            : _error != null
            ? _errorState()
            : TabBarView(
                children: [
                  _overviewTab(),
                  _organizationsTab(),
                  _paymentsTab(),
                  _plansTab(),
                  _reportsTab(),
                  _settingsTab(),
                ],
              ),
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
            const Icon(
              Icons.admin_panel_settings_outlined,
              size: 48,
              color: GinataColors.secondary,
            ),
            const SizedBox(height: 12),
            const Text(
              'Admin console unavailable',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: GinataColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondary,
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

  Widget _overviewTab() {
    final metrics = _metrics ?? {};
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primary,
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
                      const Text(
                        'Platform overview',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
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
                  'All successful payments',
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariant),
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
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.textSecondary,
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
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: GinataColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            data.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              color: GinataColors.textMuted,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick actions',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: GinataColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'All platform changes are audit-logged with the acting administrator.',
            style: TextStyle(
              fontSize: 11,
              color: GinataColors.textSecondary,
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
      color: GinataColors.primary,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active
              ? GinataColors.outlineVariant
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
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primary,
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
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondary,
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
                  const PopupMenuItem(
                    value: 'extend_trial',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.more_time, size: 18),
                      title: Text('Extend trial by 7 days'),
                    ),
                  ),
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
              _chip(status.replaceAll('_', ' '), GinataColors.textSecondary),
              _chip('${org['property_count'] ?? 0} properties', null),
              _chip('${org['staff_count'] ?? 0} members', null),
              if (org['trial_ends_at'] != null)
                _chip(
                  'Trial ends ${GinataFormatters.formatDate(DateTime.tryParse('${org['trial_ends_at']}')?.toLocal())}',
                  GinataColors.warningOchre,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color? color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: (color ?? GinataColors.textSecondary).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: color ?? GinataColors.textSecondary,
        ),
      ),
    );
  }

  Future<void> _organizationAction(String action, Map<String, dynamic> org) async {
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
      await _changePlan(org);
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
      _notice(action == 'suspend' ? 'Organisation suspended.' : 'Organisation reactivated.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _changePlan(Map<String, dynamic> org) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _ChangePlanDialog(
        organization: org,
        plans: _plans,
      ),
    );
    if (result == null) return;
    try {
      await ApiService.updateAdminSubscription({
        'organization_id': '${org['id']}',
        'plan': result['plan'],
        'status': result['status'],
        'billing_cycle': result['billing_cycle'],
        'note': result['note'],
        'reason': result['reason'],
      });
      _notice('Subscription updated.');
      await _load();
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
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
                decoration: const InputDecoration(labelText: 'Reason (required)'),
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
                backgroundColor: GinataColors.primary,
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

  // --- Manual payments ------------------------------------------------------

  Widget _paymentsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          const Text(
            'Manual M-Pesa receipts',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: GinataColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Verify submitted receipt codes against your M-Pesa statement before approving. '
            'Approval activates the plan immediately.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: GinataColors.textSecondary,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${payment['organization_name'] ?? 'Organisation'}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primary,
                      ),
                    ),
                    Text(
                      '${payment['plan'] ?? ''} · ${payment['billing_period'] ?? ''} · '
                      '${GinataFormatters.formatKES(amount)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              _chip('${payment['status'] ?? 'pending'}', GinataColors.warningOchre),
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
            style: const TextStyle(
              fontSize: 9,
              color: GinataColors.textMuted,
            ),
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: GinataColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _verifyPayment(Map<String, dynamic> payment, String decision) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => _VerifyPaymentDialog(
        decision: decision,
        payment: payment,
      ),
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
      color: GinataColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Subscription plans',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primary,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primary,
                ),
                onPressed: _createPlan,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('New plan'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Frontend plan views load these values from the database. Changes '
            'affect new checkout quotes immediately.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: GinataColors.textSecondary,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: available
              ? GinataColors.outlineVariant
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
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.primary,
                      ),
                    ),
                    Text(
                      '${plan['id']} · ${GinataFormatters.formatKES(plan['monthly_price_kes'])}/mo · '
                      '${GinataFormatters.formatKES(plan['annual_price_kes'])}/yr',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondary,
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
      color: GinataColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
        children: [
          const Text(
            'Platform reports',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: GinataColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Generated ${GinataFormatters.formatDate(DateTime.tryParse('${reports['generated_at']}')?.toLocal())}',
            style: const TextStyle(
              fontSize: 11,
              color: GinataColors.textSecondary,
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GinataColors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Revenue ledger',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${revenue['payment_count'] ?? 0} successful payments · '
                  'average ${GinataFormatters.formatKES(revenue['average_payment'])}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                for (final raw
                    in ((revenue['by_plan'] as List?) ?? const []))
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
              style: const TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.bold,
              color: GinataColors.primary,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: GinataColors.primary,
            ),
          ),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            const Text(
              'No data yet.',
              style: TextStyle(
                fontSize: 11,
                color: GinataColors.textMuted,
              ),
            )
          else
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  row,
                  style: const TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondary,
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
        fileName: 'ginata_revenue_${DateTime.now().toIso8601String().substring(0, 10)}.csv',
        mimeType: 'text/csv',
      );
    } catch (error) {
      _notice(error.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  // --- Settings -------------------------------------------------------------

  Widget _settingsTab() {
    return RefreshIndicator(
      onRefresh: _load,
      color: GinataColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'System settings',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primary,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primary,
                ),
                onPressed: _addSetting,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Values may be text, numbers, booleans or JSON. Changes are audit-logged.',
            style: TextStyle(
              fontSize: 11.5,
              color: GinataColors.textSecondary,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariant),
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
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  display,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: GinataColors.textSecondary,
                  ),
                ),
                if ('${setting['description'] ?? ''}'.isNotEmpty)
                  Text(
                    '${setting['description']}',
                    style: const TextStyle(
                      fontSize: 9.5,
                      color: GinataColors.textMuted,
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 12,
          color: GinataColors.textSecondary,
        ),
      ),
    );
  }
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

class _ChangePlanDialog extends StatefulWidget {
  final Map<String, dynamic> organization;
  final List<dynamic> plans;

  const _ChangePlanDialog({required this.organization, required this.plans});

  @override
  State<_ChangePlanDialog> createState() => _ChangePlanDialogState();
}

class _ChangePlanDialogState extends State<_ChangePlanDialog> {
  String _plan = 'starter';
  String _status = 'active';
  String _billingCycle = 'monthly';
  final _reason = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = '${widget.organization['subscription_plan'] ?? 'starter'}';
    if (const {'starter', 'pro', 'premium'}.contains(current)) _plan = current;
    final status = '${widget.organization['subscription_status'] ?? 'active'}';
    if (const {
      'active',
      'trialing',
      'past_due',
      'cancelled',
      'expired',
    }.contains(status)) {
      _status = status;
    }
  }

  @override
  void dispose() {
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Subscription · ${widget.organization['name']}'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _plan,
                decoration: const InputDecoration(labelText: 'Plan'),
                items: const [
                  DropdownMenuItem(value: 'starter', child: Text('Starter')),
                  DropdownMenuItem(value: 'pro', child: Text('Pro')),
                  DropdownMenuItem(value: 'premium', child: Text('Premium')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _plan = value);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'trialing', child: Text('Trialing')),
                  DropdownMenuItem(value: 'past_due', child: Text('Past due')),
                  DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
                  DropdownMenuItem(value: 'expired', child: Text('Expired')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _status = value);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _billingCycle,
                decoration: const InputDecoration(labelText: 'Billing cycle'),
                items: const [
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  DropdownMenuItem(value: 'annual', child: Text('Annual')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _billingCycle = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                decoration: const InputDecoration(
                  labelText: 'Internal note (optional)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reason,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Reason (required, audit log)',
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
          style: FilledButton.styleFrom(backgroundColor: GinataColors.primary),
          onPressed: () {
            if (_reason.text.trim().length < 3) {
              setState(() => _error = 'Give a short reason for the change.');
              return;
            }
            Navigator.pop(context, {
              'plan': _plan,
              'status': _status,
              'billing_cycle': _billingCycle,
              'note': _note.text.trim(),
              'reason': _reason.text.trim(),
            });
          },
          child: const Text('Save subscription'),
        ),
      ],
    );
  }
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
                style: const TextStyle(
                  fontSize: 11.5,
                  color: GinataColors.textSecondary,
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
                : GinataColors.primary,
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
              const Text(
                'Entitlements',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primary,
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
          style: FilledButton.styleFrom(backgroundColor: GinataColors.primary),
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
          style: FilledButton.styleFrom(backgroundColor: GinataColors.primary),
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
