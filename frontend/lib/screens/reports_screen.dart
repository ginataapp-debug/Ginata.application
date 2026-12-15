import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../widgets/pdf_viewer.dart';
import 'subscription_screen.dart';

/// Daily, weekly, monthly, annual and custom financial reports with
/// per-property occupancy and ADR, plus CSV/PDF exports.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> with VisibleWorkspaceRead<ReportsScreen> {
  @override
  Future<void> readVisibleData() async {
    if (_loading || _exporting) return;
    await _load(quiet: true);
  }


  static const _periods = ['daily', 'weekly', 'monthly', 'annual', 'custom'];

  Map<String, dynamic>? _report;
  String _period = 'monthly';
  DateTimeRange? _range;
  bool _loading = true;
  bool _exporting = false;
  String? _error;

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
      final report = await ApiService.fetchFinancialReport(
        period: _period,
        startDate: _range == null ? null : _isoDate(_range!.start),
        endDate: _range == null ? null : _isoDate(_range!.end),
      );
      if (!mounted) return;
      setState(() {
        _error = null;
        _report = report;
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

  String _isoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange:
          _range ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 29)),
            end: now,
          ),
      helpText: 'Select report dates',
    );
    if (picked == null) return;
    setState(() {
      _range = picked;
      _period = 'custom';
    });
    await _load();
  }

  Future<void> _export(String format) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await ApiService.downloadFinancialReport(
        format: format,
        period: _period,
        startDate: _range == null ? null : _isoDate(_range!.start),
        endDate: _range == null ? null : _isoDate(_range!.end),
      );
      if (!mounted) return;
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      await saveDocumentToDevice(
        context,
        bytes: bytes,
        fileName: 'ginata_financial_report_$stamp.$format',
        mimeType: format == 'pdf' ? 'application/pdf' : 'text/csv',
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceAll('Exception: ', '');
      if (message.toLowerCase().contains('plan') ||
          message.toLowerCase().contains('premium')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: GinataColors.warningOchre,
            action: SnackBarAction(
              label: 'View plans',
              textColor: Colors.white,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const SubscriptionScreen(),
                ),
              ),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $message'),
            backgroundColor: GinataColors.alertTerracotta,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Financial Reports'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export report',
            enabled: !_exporting && _report != null,
            onSelected: _export,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'csv',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.table_view_outlined, size: 18),
                  title: Text('Export CSV'),
                ),
              ),
              PopupMenuItem(
                value: 'pdf',
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.picture_as_pdf_outlined, size: 18),
                  title: Text('Export PDF'),
                ),
              ),
            ],
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: GinataColors.primaryOf(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            _periodSelector(),
            if (_period == 'custom' || _range != null) ...[
              const SizedBox(height: 10),
              _rangeRow(),
            ],
            const SizedBox(height: 16),
            if (_loading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(color: GinataColors.primaryOf(context)),
                ),
              )
            else if (_error != null)
              _errorCard()
            else if (_report != null) ...[
              _summaryGrid(),
              const SizedBox(height: 20),
              _chartCard(),
              const SizedBox(height: 20),
              _perPropertySection(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _periodSelector() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _periods.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final value = _periods[index];
          final selected = _period == value;
          return ChoiceChip(
            label: Text(
              value == 'custom'
                  ? 'Custom'
                  : '${value[0].toUpperCase()}${value.substring(1)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected
                    ? Colors.white
                    : GinataColors.textSecondaryOf(context),
              ),
            ),
            selected: selected,
            selectedColor: GinataColors.primary,
            backgroundColor: GinataColors.surfaceOf(context),
            side: BorderSide(
              color: selected
                  ? GinataColors.primary
                  : GinataColors.outlineVariantOf(context),
            ),
            onSelected: (_) {
              if (value == 'custom') {
                _pickRange();
              } else {
                setState(() {
                  _period = value;
                  _range = null;
                });
                _load();
              }
            },
          );
        },
      ),
    );
  }

  Widget _rangeRow() {
    final label = _range == null
        ? 'Choose a custom date range'
        : '${GinataFormatters.formatDate(_range!.start)} – '
              '${GinataFormatters.formatDate(_range!.end)}';
    return Row(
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
        TextButton.icon(
          onPressed: _pickRange,
          icon: const Icon(Icons.date_range_outlined, size: 16),
          label: const Text('Change dates'),
        ),
      ],
    );
  }

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 38,
            color: GinataColors.secondaryOf(context),
          ),
          const SizedBox(height: 10),
          Text(
            'Reports could not be loaded',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: GinataColors.primaryOf(context),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _error ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.replay_rounded, size: 16),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }

  Widget _summaryGrid() {
    final report = _report ?? {};
    final metrics = [
      _Metric(
        'Verified revenue',
        GinataFormatters.formatKES(report['verified_revenue']),
        Icons.verified_outlined,
        GinataColors.successSage,
        'Cash received',
      ),
      _Metric(
        'Booked revenue',
        GinataFormatters.formatKES(report['gross_booked_revenue']),
        Icons.receipt_long_outlined,
        GinataColors.primary,
        'Confirmed stays',
      ),
      _Metric(
        'Expenses',
        GinataFormatters.formatKES(report['total_expenses']),
        Icons.payments_outlined,
        GinataColors.warningOchre,
        'Operating costs',
      ),
      _Metric(
        'Verified net profit',
        GinataFormatters.formatKES(report['verified_net_profit']),
        Icons.trending_up,
        GinataColors.primary,
        'Verified − expenses',
      ),
      _Metric(
        'Occupancy',
        '${report['occupancy_rate'] ?? 0}%',
        Icons.event_available_outlined,
        const Color(0xFF1D4ED8),
        '${report['nights_booked'] ?? 0} nights booked',
      ),
      _Metric(
        'Average nightly rate',
        GinataFormatters.formatKES(report['adr']),
        Icons.night_shelter_outlined,
        GinataColors.secondary,
        'ADR',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 6
            : constraints.maxWidth >= 680
            ? 3
            : 2;
        final width =
            (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final metric in metrics)
              SizedBox(width: width, child: _metricCard(metric)),
          ],
        );
      },
    );
  }

  Widget _metricCard(_Metric metric) {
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
              Icon(metric.icon, size: 14, color: metric.color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  metric.label,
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
              metric.value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: GinataColors.primaryOf(context),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            metric.caption,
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

  Widget _chartCard() {
    final report = _report ?? {};
    final series = ((report['series'] as List?) ?? const [])
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    final maxValue = series.fold<double>(0, (max, row) {
      final revenue = double.tryParse('${row['verified_revenue']}') ?? 0;
      final expenses = double.tryParse('${row['expenses']}') ?? 0;
      return [max, revenue, expenses].reduce((a, b) => a > b ? a : b);
    });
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Revenue vs expenses',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              _legendDot('Revenue', GinataColors.primary),
              const SizedBox(width: 10),
              _legendDot('Expenses', GinataColors.brassGold),
            ],
          ),
          const SizedBox(height: 14),
          if (series.isEmpty)
            Text(
              'No activity in this period.',
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondaryOf(context),
              ),
            )
          else
            SizedBox(
              height: 170,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final itemWidth = series.length > 8
                      ? 54.0
                      : constraints.maxWidth / series.length;
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final row in series)
                          SizedBox(
                            width: itemWidth,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Expanded(
                                          child: _bar(
                                            double.tryParse(
                                                  '${row['verified_revenue']}',
                                                ) ??
                                                0,
                                            maxValue,
                                            GinataColors.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: _bar(
                                            double.tryParse(
                                                  '${row['expenses']}',
                                                ) ??
                                                0,
                                            maxValue,
                                            GinataColors.brassGold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${row['label'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      color: GinataColors.textMutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            color: GinataColors.textMutedOf(context),
          ),
        ),
      ],
    );
  }

  Widget _bar(double value, double maxValue, Color color) {
    final fraction = maxValue <= 0 ? 0.0 : (value / maxValue).clamp(0.0, 1.0);
    return FractionallySizedBox(
      heightFactor: fraction == 0 ? 0.01 : fraction,
      alignment: Alignment.bottomCenter,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.85),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
      ),
    );
  }

  Widget _perPropertySection() {
    final rows = ((_report?['per_property'] as List?) ?? const [])
        .map((raw) => Map<String, dynamic>.from(raw as Map))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Per-property performance',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: GinataColors.primaryOf(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          'Occupancy and ADR are calculated from nights within the selected dates.',
          style: TextStyle(
            fontSize: 11,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GinataColors.surfaceOf(context),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'No property activity for this period.',
              style: TextStyle(
                fontSize: 12,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          )
        else
          for (final row in rows) _propertyCard(row),
      ],
    );
  }

  Widget _propertyCard(Map<String, dynamic> row) {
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
                child: Text(
                  '${row['property_name'] ?? 'Property'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer.withValues(
                    alpha: 0.5,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${row['status'] ?? 'active'}',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              _metricText('Bookings', '${row['bookings'] ?? 0}'),
              _metricText('Nights', '${row['nights_booked'] ?? 0}'),
              _metricText('Occupancy', '${row['occupancy_rate'] ?? 0}%'),
              _metricText('ADR', GinataFormatters.formatKES(row['adr'])),
              _metricText(
                'Revenue',
                GinataFormatters.formatKES(row['verified_revenue']),
              ),
              _metricText(
                'Expenses',
                GinataFormatters.formatKES(row['expenses']),
              ),
              _metricText(
                'Net',
                GinataFormatters.formatKES(row['net_profit']),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricText(String label, String value) {
    return SizedBox(
      width: 96,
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: GinataColors.textPrimaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Metric {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String caption;

  const _Metric(this.label, this.value, this.icon, this.color, this.caption);
}
