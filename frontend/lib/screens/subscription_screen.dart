import '../services/workspace_updates.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../widgets/pdf_viewer.dart';

/// Subscription and billing workspace. Plans, prices and limits are always
/// loaded from the backend; nothing is hardcoded here. On Android the screen is
/// consumption-only and never offers M-Pesa checkout, per Play policy.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> with VisibleWorkspaceRead<SubscriptionScreen> {
  @override
  Future<void> readVisibleData() async {
    if (_loading || _busy) return;
    await _load(quiet: true);
  }


  Map<String, dynamic>? _subscription;
  List<dynamic> _payments = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String _billingPeriod = 'monthly';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        ApiService.fetchSubscriptionDetails(),
        ApiService.fetchSubscriptionPayments(),
      ]);
      if (!mounted) return;
      setState(() {
        _error = null;
        _subscription = Map<String, dynamic>.from(results[0] as Map);
        _payments = results[1] as List<dynamic>;
        _loading = false;
      });
    } catch (error) {
      if (quiet) return;
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        _notice(error.toString().replaceAll('Exception: ', ''), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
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

  Future<void> _startTrial() async {
    await _run(() async {
      final result = await ApiService.startProTrial();
      _notice('${result['message'] ?? 'Trial started.'}');
      await _load();
    });
  }

  Future<void> _cancelAutoRenew() async {
    await _run(() async {
      final result = await ApiService.cancelSubscriptionAutoRenew();
      _notice('${result['message'] ?? 'Automatic renewal is off.'}');
      await _load();
    });
  }

  Future<void> _downgrade() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to Starter?'),
        content: const Text(
          'Your plan changes at the end of the paid period. Properties, bookings, '
          'documents and financial history are always preserved. If you have more '
          'properties than Starter allows, you can choose which ones stay active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep current plan'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move to Starter'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      final result = await ApiService.downgradeToStarter();
      _notice('${result['message'] ?? 'Downgrade scheduled.'}');
      await _load();
    });
  }

  Future<void> _selectActiveProperties() async {
    List<dynamic> properties;
    try {
      properties = await ApiService.fetchProperties();
    } catch (error) {
      _notice('Could not load properties: $error', error: true);
      return;
    }
    if (!mounted) return;
    final selected = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => _PropertySelectionDialog(properties: properties),
    );
    if (selected == null) return;
    await _run(() async {
      final result = await ApiService.selectActiveProperties(selected.toList());
      _notice('${result['message'] ?? 'Property selection saved.'}');
      await _load();
    });
  }

  Future<void> _showCheckout(Map<String, dynamic> plan) async {
    if (!kIsWeb) return;
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: GinataColors.surfaceOf(context),
      builder: (ctx) =>
          _CheckoutSheet(plan: plan, billingPeriod: _billingPeriod),
    );
    if (result != null && mounted) {
      final payment = result['payment'];
      if (payment is Map) {
        await _showPaymentReceipt(Map<String, dynamic>.from(payment));
      } else {
        _notice('${result['message'] ?? 'Payment submitted.'}');
      }
      await _load();
    }
  }

  Future<void> _showPaymentReceipt(Map<String, dynamic> payment) async {
    final receipt = [
      payment['mpesa_receipt_number'],
      payment['submitted_receipt_reference'],
    ].where((value) => (value ?? '').toString().isNotEmpty).join(' · ');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: GinataColors.successSage),
            SizedBox(width: 8),
            Expanded(child: Text('Payment confirmed')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your ${payment['plan'] ?? ''} plan is active. A receipt is ready to download.',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            _receiptRow(
              'Amount',
              GinataFormatters.formatKES(payment['amount']),
            ),
            _receiptRow('Billing', '${payment['billing_period'] ?? 'monthly'}'),
            if (receipt.isNotEmpty) _receiptRow('M-Pesa receipt', receipt),
            _receiptRow(
              'Date',
              _formatDateTime(
                payment['transaction_date'] ?? payment['created_at'],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await _downloadReceipt(payment);
            },
            icon: const Icon(Icons.download_outlined, size: 17),
            label: const Text('Download receipt'),
          ),
        ],
      ),
    );
  }

  Widget _receiptRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textMutedOf(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: GinataColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Subscription & Billing'),
        actions: [
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : _error != null
          ? _errorState()
          : RefreshIndicator(
              onRefresh: _load,
              color: GinataColors.primaryOf(context),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                children: [
                  _statusCard(),
                  if (_subscription?['requires_property_selection'] == true)
                    _propertySelectionCard(),
                  if (_canStartTrial) _trialCard(),
                  const SizedBox(height: 20),
                  _sectionHeader(
                    'Plans',
                    'Prices and limits are managed by Ginata and loaded securely.',
                  ),
                  const SizedBox(height: 10),
                  _billingToggle(),
                  const SizedBox(height: 12),
                  ..._planCards(),
                  const SizedBox(height: 18),
                  _sectionHeader(
                    'Compare plans',
                    'Limits and features are enforced by Ginata in real time.',
                  ),
                  const SizedBox(height: 10),
                  _featureComparisonTable(),
                  const SizedBox(height: 20),
                  if (_isPaidPlan) _manageCard(),
                  const SizedBox(height: 20),
                  _sectionHeader(
                    'Payment history',
                    'STK Push and manually submitted M-Pesa receipts.',
                  ),
                  const SizedBox(height: 10),
                  _paymentHistory(),
                ],
              ),
            ),
    );
  }

  bool get _canStartTrial {
    final sub = _subscription;
    if (sub == null) return false;
    final plan = '${sub['plan'] ?? 'starter'}';
    final trialUsed = sub['trial_used'] == true;
    return !trialUsed && (plan == 'starter' || plan == 'trial');
  }

  bool get _isPaidPlan {
    final plan = '${_subscription?['plan'] ?? 'starter'}';
    return plan == 'pro' || plan == 'premium' || plan == 'trial';
  }

  Widget _errorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: GinataColors.secondaryOf(context),
            ),
            const SizedBox(height: 12),
            Text(
              'Billing is temporarily unavailable',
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
              icon: const Icon(Icons.replay_rounded, size: 16),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusCard() {
    final sub = _subscription ?? {};
    final usage = Map<String, dynamic>.from((sub['usage'] as Map?) ?? const {});
    final active = int.tryParse('${usage['active_properties'] ?? 0}') ?? 0;
    final maxProps = usage['max_properties'];
    final maxValue = maxProps == null ? null : (int.tryParse('$maxProps') ?? 0);
    final storageUsed =
        double.tryParse('${usage['storage_used_mb'] ?? 0}') ?? 0;
    final storageLimit =
        double.tryParse('${usage['storage_limit_mb'] ?? 0}') ?? 0;
    final trialDays = sub['days_left_in_trial'];
    final status = '${sub['status'] ?? ''}';
    final planName = '${sub['plan_name'] ?? sub['plan'] ?? 'Starter'}';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [GinataColors.primary, Color(0xFF0B4A3C)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: GinataColors.primaryOf(context).withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.workspace_premium_outlined,
                  color: GinataColors.brassGold,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      status == 'trialing'
                          ? 'Pro trial'
                          : status == 'active'
                          ? 'Active subscription'
                          : status.replaceAll('_', ' '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              if (trialDays != null && status == 'trialing')
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: GinataColors.brassGold,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$trialDays day${trialDays == 1 ? '' : 's'} left',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.primaryOf(context),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '${sub['upgrade_message'] ?? ''}',
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: Colors.white,
            ),
          ),
          if (sub['current_period_end'] != null) ...[
            const SizedBox(height: 6),
            Text(
              'Renews / ends: ${_formatDateTime(sub['current_period_end'])}',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
          const SizedBox(height: 16),
          _usageBar(
            label: 'Active properties',
            value: maxValue == null || maxValue <= 0
                ? '$active'
                : '$active of $maxValue',
            progress: maxValue == null || maxValue <= 0
                ? null
                : (active / maxValue).clamp(0.0, 1.0),
          ),
          const SizedBox(height: 10),
          _usageBar(
            label: 'Media storage',
            value: storageLimit <= 0
                ? '${storageUsed.toStringAsFixed(1)} MB'
                : '${storageUsed.toStringAsFixed(1)} of ${storageLimit.toStringAsFixed(0)} MB',
            progress: storageLimit <= 0
                ? null
                : (storageUsed / storageLimit).clamp(0.0, 1.0),
          ),
        ],
      ),
    );
  }

  Widget _usageBar({
    required String label,
    required String value,
    double? progress,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 4,
            backgroundColor: Colors.white.withValues(alpha: 0.16),
            valueColor: const AlwaysStoppedAnimation<Color>(
              GinataColors.brassGold,
            ),
          ),
        ),
      ],
    );
  }

  Widget _propertySelectionCard() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.warningContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: GinataColors.warningOchre.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune, size: 18, color: GinataColors.warningOchre),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Choose which properties stay active',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.warningOchre,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'You have more active properties than your current plan allows. '
            'Nothing is deleted — archived properties and their history remain available.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _selectActiveProperties,
            icon: const Icon(Icons.checklist, size: 16),
            label: const Text('Select active properties'),
          ),
        ],
      ),
    );
  }

  Widget _trialCard() {
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GinataColors.brassGold.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: GinataColors.brassGold.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.auto_awesome,
              color: GinataColors.brassGold,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Try Pro free for 7 days',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'No payment details required. When the trial ends your account '
                  'moves to Starter automatically and nothing is deleted.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: GinataColors.primaryOf(context),
                    foregroundColor: GinataColors.onPrimaryOf(context),
                  ),
                  onPressed: _busy ? null : _startTrial,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Start 7-day Pro trial'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: GinataColors.primaryOf(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 11.5,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
      ],
    );
  }

  Widget _billingToggle() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: GinataColors.surfaceContainerOf(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(child: _toggleOption('Monthly', 'monthly')),
          Expanded(child: _toggleOption('Annual', 'annual')),
        ],
      ),
    );
  }

  Widget _toggleOption(String label, String value) {
    final selected = _billingPeriod == value;
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: () => setState(() => _billingPeriod = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? GinataColors.primary
                : GinataColors.textSecondaryOf(context),
          ),
        ),
      ),
    );
  }

  List<Widget> _planCards() {
    final plans = (_subscription?['plans'] as List?) ?? const [];
    if (plans.isEmpty) {
      return [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: GinataColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            'Plans are temporarily unavailable. We’ll check again automatically.',
            style: TextStyle(color: GinataColors.textSecondaryOf(context)),
          ),
        ),
      ];
    }
    return [
      for (final raw in plans) _planCard(Map<String, dynamic>.from(raw as Map)),
    ];
  }

  Widget _planCard(Map<String, dynamic> plan) {
    final id = '${plan['id'] ?? ''}';
    final currentPlan = '${_subscription?['plan'] ?? 'starter'}';
    final isCurrent =
        id == currentPlan || (currentPlan == 'trial' && id == 'pro');
    final monthly = num.tryParse('${plan['price_kes_monthly'] ?? 0}') ?? 0;
    final annual = num.tryParse('${plan['price_kes_annual'] ?? 0}') ?? 0;
    final price = _billingPeriod == 'annual' ? annual : monthly;
    final maxProperties = plan['max_properties'];
    final features = Map<String, dynamic>.from(
      (plan['entitlements'] as Map?) ?? const {},
    );
    final featureLabels = <String>[
      if (features['google_forms'] == true) 'Google Forms check-ins',
      if (features['ical_sync'] == true) 'Channel iCal sync',
      if (features['finance_export'] == true) 'Financial exports',
      if (features['standard_branding'] == true) 'Preset brand colours',
      if (features['logo_upload'] == true) 'Logo upload',
      if (features['custom_branding'] == true) 'Custom branding',
      if (features['custom_documents'] == true) 'Branded documents',
      if (features['staff_accounts'] == true) 'Staff accounts',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCurrent
              ? GinataColors.primary
              : GinataColors.outlineVariantOf(context),
          width: isCurrent ? 1.6 : 1,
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
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${plan['name'] ?? id}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: GinataColors.secondaryContainer,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'CURRENT',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.6,
                                color: GinataColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if ('${plan['description'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        '${plan['description']}',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price <= 0 ? 'Free' : GinataFormatters.formatKES(price),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.primaryOf(context),
                    ),
                  ),
                  Text(
                    price <= 0
                        ? 'forever'
                        : (_billingPeriod == 'annual' ? '/year' : '/month'),
                    style: TextStyle(
                      fontSize: 10,
                      color: GinataColors.textMutedOf(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _chip(
                maxProperties == null
                    ? 'Unlimited properties'
                    : 'Up to $maxProperties properties',
              ),
              _chip('${plan['storage_limit_mb'] ?? 0} MB storage'),
              for (final label in featureLabels) _chip(label),
            ],
          ),
          const SizedBox(height: 12),
          if (isCurrent)
            Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  size: 16,
                  color: GinataColors.successSage,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    currentPlan == 'trial'
                        ? 'Your trial includes Pro features'
                        : 'This is your current plan',
                    style: TextStyle(
                      fontSize: 12,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ),
              ],
            )
          else if (!kIsWeb)
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: GinataColors.secondaryOf(context),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Plan changes and billing are handled through the Ginata website for '
                    'now. Your workspace data and records are always preserved.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ),
              ],
            )
          else if (id != 'starter' && _subscription?['live_checkout'] != true)
            SelectableText(
              'Online checkout is unavailable. For ${plan['name'] ?? id} access, email ginata.app@gmail.com.',
            )
          else
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primaryOf(context),
                  foregroundColor: GinataColors.onPrimaryOf(context),
                ),
                onPressed: _busy
                    ? null
                    : (id == 'starter'
                          ? _downgrade
                          : () => _showCheckout(plan)),
                child: Text(
                  id == 'starter'
                      ? 'Move to Starter'
                      : 'Choose ${plan['name'] ?? id}',
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: GinataColors.surfaceSubduedOf(context),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: GinataColors.textSecondaryOf(context),
        ),
      ),
    );
  }

  Widget _featureComparisonTable() {
    final plans = ((_subscription?['plans'] as List?) ?? const [])
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    if (plans.isEmpty) return const SizedBox.shrink();

    String limit(Map<String, dynamic> plan) {
      final max = plan['max_properties'];
      return max == null ? 'Unlimited' : '$max';
    }

    String storage(Map<String, dynamic> plan) {
      final mb = (plan['storage_limit_mb'] as num?)?.toInt() ?? 0;
      if (mb >= 1024) {
        final gb = mb / 1024;
        return '${gb.toStringAsFixed(gb % 1 == 0 ? 0 : 1)} GB';
      }
      return '$mb MB';
    }

    String flag(Map<String, dynamic> plan, String key) =>
        (plan['entitlements'] as Map?)?[key] == true ? 'yes' : 'no';

    final rows = <Map<String, dynamic>>[
      {'label': 'Active properties', 'value': limit},
      {'label': 'Photo storage', 'value': storage},
      {
        'label': 'Google Forms check-ins',
        'value': (Map<String, dynamic> p) => flag(p, 'google_forms'),
      },
      {
        'label': 'Channel iCal sync',
        'value': (Map<String, dynamic> p) => flag(p, 'ical_sync'),
      },
      {
        'label': 'Financial exports',
        'value': (Map<String, dynamic> p) => flag(p, 'finance_export'),
      },
      {
        'label': 'Logo upload',
        'value': (Map<String, dynamic> p) => flag(p, 'logo_upload'),
      },
      {
        'label': 'Custom branding',
        'value': (Map<String, dynamic> p) => flag(p, 'custom_branding'),
      },
      {
        'label': 'Branded documents',
        'value': (Map<String, dynamic> p) => flag(p, 'custom_documents'),
      },
      {
        'label': 'Staff accounts',
        'value': (Map<String, dynamic> p) => flag(p, 'staff_accounts'),
      },
    ];

    Widget cell(String text, {bool header = false, bool center = false}) {
      final isYes = text == 'yes';
      final isNo = text == 'no';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: isYes
            ? const Icon(
                Icons.check_circle,
                size: 16,
                color: GinataColors.successSage,
              )
            : isNo
            ? Icon(
                Icons.remove,
                size: 15,
                color: GinataColors.textMutedOf(context).withValues(alpha: 0.6),
              )
            : Text(
                text,
                textAlign: center ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  fontSize: header ? 11 : 10.5,
                  fontWeight: header ? FontWeight.bold : FontWeight.w500,
                  color: header
                      ? GinataColors.primary
                      : GinataColors.textSecondaryOf(context),
                ),
              ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const FixedColumnWidth(92),
          columnWidths: const {0: FixedColumnWidth(150)},
          border: TableBorder(
            horizontalInside: BorderSide(
              color: GinataColors.outlineVariantOf(
                context,
              ).withValues(alpha: 0.6),
            ),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: GinataColors.surfaceSubduedOf(
                  context,
                ).withValues(alpha: 0.7),
              ),
              children: [
                cell('Feature', header: true),
                for (final plan in plans)
                  cell(
                    '${plan['name'] ?? plan['id']}',
                    header: true,
                    center: true,
                  ),
              ],
            ),
            for (final row in rows)
              TableRow(
                children: [
                  cell('${row['label']}', center: false),
                  for (final plan in plans)
                    cell(
                      (row['value'] as String Function(Map<String, dynamic>))(
                        plan,
                      ),
                      center: true,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _manageCard() {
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
            'Manage subscription',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Changes are applied safely and never delete your records.',
            style: TextStyle(
              fontSize: 11.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          if (!kIsWeb)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: GinataColors.secondaryOf(context),
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Plan changes and billing are handled through the Ginata website for '
                    'now. Your workspace data and records are always preserved.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ),
              ],
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_subscription?['auto_renew'] == true)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _cancelAutoRenew,
                    icon: const Icon(Icons.pause_circle_outline, size: 16),
                    label: const Text('Turn off auto-renew'),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _downgrade,
                  icon: const Icon(Icons.south, size: 16),
                  label: const Text('Move to Starter'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _paymentHistory() {
    if (_payments.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: GinataColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          'No subscription payments yet. Your M-Pesa receipts will appear here.',
          style: TextStyle(
            fontSize: 12,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final raw in _payments.take(12))
          _paymentTile(Map<String, dynamic>.from(raw as Map)),
      ],
    );
  }

  Widget _paymentTile(Map<String, dynamic> payment) {
    final status = '${payment['status'] ?? 'pending'}';
    final color = switch (status) {
      'successful' => GinataColors.successSage,
      'failed' || 'cancelled' || 'expired' => GinataColors.alertTerracotta,
      'under_review' => GinataColors.warningOchre,
      _ => GinataColors.secondary,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.receipt_long_outlined, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${payment['plan'] ?? ''} · ${payment['billing_period'] ?? ''} · '
                  '${GinataFormatters.formatKES(payment['amount'])}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  [
                    if ((payment['mpesa_receipt_number'] ?? '')
                        .toString()
                        .isNotEmpty)
                      'Receipt ${payment['mpesa_receipt_number']}',
                    if ((payment['submitted_receipt_reference'] ?? '')
                        .toString()
                        .isNotEmpty)
                      'Submitted ${payment['submitted_receipt_reference']}',
                    _formatDateTime(
                      payment['transaction_date'] ?? payment['created_at'],
                    ),
                  ].where((value) => value.isNotEmpty).join(' · '),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                if ((payment['failure_reason'] ?? '').toString().isNotEmpty)
                  Text(
                    '${payment['failure_reason']}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: GinataColors.alertTerracotta,
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  status.replaceAll('_', ' '),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
              if (status == 'successful') ...[
                const SizedBox(height: 2),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _downloadReceipt(payment),
                  child: Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.download_outlined,
                      size: 17,
                      color: GinataColors.primaryOf(context),
                      semanticLabel: 'Download receipt',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _downloadReceipt(Map<String, dynamic> payment) async {
    final id = '${payment['id'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final bytes = await ApiService.downloadSubscriptionReceipt(id);
      if (!mounted) return;
      await saveDocumentToDevice(
        context,
        bytes: bytes,
        fileName: 'ginata-receipt-${id.substring(0, 8)}.pdf',
        mimeType: 'application/pdf',
      );
    } catch (error) {
      if (mounted) {
        _notice(
          'Could not download receipt: ${error.toString().replaceAll('Exception: ', '')}',
          error: true,
        );
      }
    }
  }

  String _formatDateTime(dynamic value) {
    if (value == null) return '';
    final parsed = DateTime.tryParse('$value');
    if (parsed == null) return '$value';
    final local = parsed.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }
}

class _CheckoutSheet extends StatefulWidget {
  final Map<String, dynamic> plan;
  final String billingPeriod;

  const _CheckoutSheet({required this.plan, required this.billingPeriod});

  @override
  State<_CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<_CheckoutSheet> {
  final _phoneController = TextEditingController();
  final _receiptController = TextEditingController();
  bool _busy = false;
  bool _manual = false;
  String? _error;
  String? _status;
  String? _checkoutRequestId;
  int _pollCount = 0;
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _phoneController.dispose();
    _receiptController.dispose();
    super.dispose();
  }

  num get _amount {
    final monthly =
        num.tryParse('${widget.plan['price_kes_monthly'] ?? 0}') ?? 0;
    final annual = num.tryParse('${widget.plan['price_kes_annual'] ?? 0}') ?? 0;
    return widget.billingPeriod == 'annual' ? annual : monthly;
  }

  String get _planId => '${widget.plan['id'] ?? ''}';

  Future<void> _reviewAndSubmit() async {
    final phone = _phoneController.text.trim();
    if (phone.length < 9) {
      setState(() => _error = 'Enter a valid M-Pesa phone number.');
      return;
    }
    if (_manual && _receiptController.text.trim().length < 6) {
      setState(
        () => _error = 'Enter the M-Pesa receipt code (at least 6 characters).',
      );
      return;
    }
    final planName = '${widget.plan['name'] ?? _planId}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Review your order'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _reviewRow('Plan', planName),
            _reviewRow(
              'Billing',
              widget.billingPeriod == 'annual' ? 'Annual' : 'Monthly',
            ),
            _reviewRow('Amount', GinataFormatters.formatKES(_amount)),
            _reviewRow('M-Pesa number', _phoneController.text.trim()),
            _reviewRow(
              'Method',
              _manual ? 'Already paid — verify receipt' : 'STK Push prompt',
            ),
            const SizedBox(height: 10),
            Text(
              _manual
                  ? 'Ginata will verify the receipt before activating the plan.'
                  : 'A payment prompt will be sent to your phone. Enter your M-Pesa PIN to complete the payment.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.primaryOf(context),
              foregroundColor: GinataColors.onPrimaryOf(context),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_manual ? 'Submit receipt' : 'Confirm & pay'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (_manual) {
      await _submitReceipt();
    } else {
      await _payWithMpesa();
    }
  }

  Widget _reviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textMutedOf(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: GinataColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _payWithMpesa() async {
    final phone = _phoneController.text.trim();
    if (phone.length < 9) {
      setState(() => _error = 'Enter a valid M-Pesa phone number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _status = 'Sending an M-Pesa request to your phone...';
    });
    try {
      final result = await ApiService.initiateSubscriptionStkPush(
        plan: _planId,
        billingPeriod: widget.billingPeriod,
        phoneNumber: phone,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _checkoutRequestId = '${result['checkout_request_id'] ?? ''}';
        _status =
            '${result['message'] ?? 'Check your phone and enter your M-Pesa PIN.'}';
      });
      _startPolling();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollCount = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      _pollCount += 1;
      if (_pollCount > 24) {
        timer.cancel();
        if (mounted) {
          setState(() {
            _status =
                'Still waiting for M-Pesa confirmation. You can close this sheet; '
                'the payment will appear in your history once confirmed.';
          });
        }
        return;
      }
      try {
        final status = await ApiService.fetchDarajaStatus();
        final payments = (status['payments'] as List?) ?? const [];
        Map<String, dynamic>? match;
        for (final raw in payments) {
          final payment = Map<String, dynamic>.from(raw as Map);
          if (_checkoutRequestId != null &&
              '${payment['checkout_request_id'] ?? ''}' == _checkoutRequestId) {
            match = payment;
            break;
          }
        }
        match ??= payments.isEmpty
            ? null
            : Map<String, dynamic>.from(payments.first as Map);
        final paymentStatus = '${match?['status'] ?? ''}';
        if (paymentStatus == 'successful') {
          timer.cancel();
          if (!mounted) return;
          Navigator.pop(context, {
            'message': 'Payment confirmed. Your plan is now active.',
            'payment': match,
          });
          return;
        }
        if (paymentStatus == 'failed' ||
            paymentStatus == 'cancelled' ||
            paymentStatus == 'expired' ||
            paymentStatus == 'under_review') {
          timer.cancel();
          if (!mounted) return;
          setState(() {
            _busy = false;
            _error = paymentStatus == 'under_review'
                ? '${match?['failure_reason'] ?? 'Payment needs manual review. Our team will confirm it.'}'
                : 'Payment $paymentStatus. ${match?['failure_reason'] ?? ''}';
            _status = null;
          });
        }
      } catch (_) {
        // Keep polling; transient network errors are expected.
      }
    });
  }

  Future<void> _submitReceipt() async {
    final phone = _phoneController.text.trim();
    final receipt = _receiptController.text.trim().toUpperCase();
    if (phone.length < 9) {
      setState(() => _error = 'Enter the M-Pesa phone number used to pay.');
      return;
    }
    if (receipt.length < 6) {
      setState(
        () => _error = 'Enter the M-Pesa receipt code (at least 6 characters).',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ApiService.submitManualSubscriptionPayment(
        plan: _planId,
        billingPeriod: widget.billingPeriod,
        phoneNumber: phone,
        receiptReference: receipt,
      );
      if (!mounted) return;
      Navigator.pop(context, {
        'message': '${result['message'] ?? 'Receipt submitted for review.'}',
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final planName = '${widget.plan['name'] ?? _planId}';
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, media.viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Checkout · $planName',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.billingPeriod == 'annual' ? 'Annual' : 'Monthly'} plan · '
              '${GinataFormatters.formatKES(_amount)}',
              style: TextStyle(
                fontSize: 12.5,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: GinataColors.surfaceContainerOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(child: _modeButton('Pay with M-Pesa', false)),
                  Expanded(child: _modeButton('Already paid', true)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneController,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'M-Pesa phone number',
                hintText: '07XX XXX XXX',
                prefixIcon: Icon(Icons.phone_iphone, size: 18),
              ),
            ),
            if (_manual) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _receiptController,
                enabled: !_busy,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'M-Pesa receipt code',
                  hintText: 'e.g. SFJ7X8Y2Z1',
                  prefixIcon: Icon(Icons.receipt_outlined, size: 18),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: GinataColors.errorContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: GinataColors.alertTerracotta,
                  ),
                ),
              ),
            ],
            if (_status != null) ...[
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _status!,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: GinataColors.primaryOf(context),
                  foregroundColor: GinataColors.onPrimaryOf(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _busy ? null : _reviewAndSubmit,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        _manual
                            ? Icons.upload_file_outlined
                            : Icons.lock_outline,
                        size: 17,
                      ),
                label: Text(
                  _busy
                      ? 'Please wait...'
                      : (_manual
                            ? 'Review & submit receipt'
                            : 'Review & pay with M-Pesa'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Payments are verified by Ginata before your plan changes. '
              'If anything goes wrong, your current plan stays active and your data is preserved.',
              style: TextStyle(
                fontSize: 10.5,
                height: 1.45,
                color: GinataColors.textMutedOf(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton(String label, bool manual) {
    final selected = _manual == manual;
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: _busy ? null : () => setState(() => _manual = manual),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? GinataColors.primary
                : GinataColors.textSecondaryOf(context),
          ),
        ),
      ),
    );
  }
}

class _PropertySelectionDialog extends StatefulWidget {
  final List<dynamic> properties;

  const _PropertySelectionDialog({required this.properties});

  @override
  State<_PropertySelectionDialog> createState() =>
      _PropertySelectionDialogState();
}

class _PropertySelectionDialogState extends State<_PropertySelectionDialog> {
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = {
      for (final raw in widget.properties)
        if (Map<String, dynamic>.from(raw as Map)['status'] == 'active')
          '${Map<String, dynamic>.from(raw)['id']}',
    };
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Keep these properties active'),
      content: SizedBox(
        width: 520,
        child: widget.properties.isEmpty
            ? const Text('No properties found.')
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final raw in widget.properties)
                      Builder(
                        builder: (context) {
                          final property = Map<String, dynamic>.from(
                            raw as Map,
                          );
                          final id = '${property['id']}';
                          return CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _selected.contains(id),
                            title: Text(
                              '${property['name'] ?? 'Property'}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(
                              '${property['city'] ?? ''} · '
                              '${property['status'] ?? 'active'}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onChanged: (checked) {
                              setState(() {
                                if (checked == true) {
                                  _selected.add(id);
                                } else {
                                  _selected.remove(id);
                                }
                              });
                            },
                          );
                        },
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
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('Save selection'),
        ),
      ],
    );
  }
}
