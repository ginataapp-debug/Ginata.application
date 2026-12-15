import '../services/workspace_updates.dart';
import 'calendar_hold.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/ginata_theme.dart';
import '../services/api_service.dart';
import 'manual_booking_dialog.dart';
import 'payment_modal.dart';

class UnifiedCalendarScreen extends StatefulWidget {
  final int refreshVersion;
  final VoidCallback onNewBooking;

  const UnifiedCalendarScreen({
    super.key,
    required this.onNewBooking,
    this.refreshVersion = 0,
  });

  @override
  State<UnifiedCalendarScreen> createState() => _UnifiedCalendarScreenState();
}

class _UnifiedCalendarScreenState extends State<UnifiedCalendarScreen> with VisibleWorkspaceRead<UnifiedCalendarScreen> {
  @override
  Future<void> readVisibleData() async {
    if (_isLoading || _writing) return;
    await _loadCalendar(quiet: true);
  }


  List<dynamic> _properties = [];
  List<dynamic> _reservations = [];
  bool _isLoading = true;

  String _activeView = 'Month'; // Month, Week, Day or Timeline
  String _selectedChannel = 'all';
  String _selectedPropertyId = 'all';
  String _selectedStatus = 'all';
  DateTime _anchorDate = DateTime.now();

  // Interactive Date Range Selection
  DateTime? _rangeCheckIn;
  DateTime? _rangeCheckOut;
  DateTime? _selectedDate;
  bool _writing = false;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateTime.now();
    _loadCalendar();
  }

  @override
  void didUpdateWidget(covariant UnifiedCalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _loadCalendar();
  }

  int _loadVersion = 0;
  bool _loadFailed = false;

  Future<void> _loadCalendar({bool quiet = false}) async {
    if (!mounted) return;
    final version = ++_loadVersion;
    if (!quiet) setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        ApiService.fetchProperties(),
        ApiService.fetchReservations(),
        ApiService.fetchExternalBlocks(),
      ]);
      if (!mounted || version != _loadVersion) return;
      final properties = {for (final p in results[0]) p['id']: p};
      setState(() {
        _properties = results[0];
        if (!properties.containsKey(_selectedPropertyId)) {
          if (_selectedPropertyId != 'all') _selectOnly(_today);
          _selectedPropertyId = properties.length == 1
              ? properties.keys.first.toString()
              : 'all';
        }
        _reservations = [
          ...results[1],
          for (final block in results[2])
            if (properties.containsKey(block['property_id']))
              {
                'block': block,
                'reservation_status': 'blocked',
                'booking_source': 'blocked',
                'property_id': block['property_id'],
                'property': properties[block['property_id']],
                'primary_guest': {'first_name': 'Blocked'},
                'check_in_date': block['start_date'],
                'check_out_date': block['end_date'],
              },
        ];
        _loadFailed = false;
        _isLoading = false;
      });
    } catch (_) {
      if (quiet) return;
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _loadFailed = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _manageBlock([Map? block]) async {
    if (_writing || _loadFailed || _isLoading) return;
    setState(() => _writing = true);
    bool stale = false;
    try {
      final candidates = block != null || _rangeCheckIn == null
          ? _filteredProperties
          : _openForHold;
      final saved = await manageHold(
        context,
        candidates,
        _first,
        selected: _selectedPropertyId == 'all' ? null : _selectedPropertyId,
        end: _rangeCheckOut,
        block: block,
        reviewSelection: _rangeCheckIn != null,
        onSaved: (first, id) {
          if (!mounted) return;
          _selectedPropertyId = id;
          _selectOnly(block == null ? first : _first);
        },
        onUncertain: () => stale = true,
      );
      if (mounted && (saved || stale)) await _loadCalendar();
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  List<dynamic> get _filteredReservations {
    return _reservations.where((r) {
      if (r['block'] != null) {
        return _selectedPropertyId == 'all' ||
            r['property_id'] == _selectedPropertyId;
      }
      final status = '${r['reservation_status'] ?? 'confirmed'}';
      if (_selectedStatus == 'all') {
        if (status == 'cancelled') return false;
      } else if (status != _selectedStatus) {
        return false;
      }
      if (_selectedChannel != 'all' &&
          r['booking_source'] != _selectedChannel) {
        return false;
      }
      if (_selectedPropertyId != 'all' &&
          r['property_id'].toString() != _selectedPropertyId) {
        return false;
      }
      return true;
    }).toList();
  }

  List<dynamic> get _filteredProperties {
    if (_selectedPropertyId == 'all') return _properties;
    return _properties
        .where((p) => p['id'].toString() == _selectedPropertyId)
        .toList();
  }

  bool _isDateInRange(DateTime d, String checkInStr, String checkOutStr) {
    try {
      final cin = DateTime.parse(checkInStr);
      final cout = DateTime.parse(checkOutStr);
      final checkDay = DateTime(d.year, d.month, d.day);
      final startDay = DateTime(cin.year, cin.month, cin.day);
      final endDay = DateTime(cout.year, cout.month, cout.day);
      return !checkDay.isBefore(startDay) && checkDay.isBefore(endDay);
    } catch (_) {
      return false;
    }
  }

  Color _getChannelColor(String source) {
    switch (source.toLowerCase()) {
      case 'blocked':
        return GinataColors.warningOchre;
      case 'airbnb':
        return const Color(0xFFB73247);
      case 'booking_com':
        return const Color(0xFF003580);
      case 'phone':
        return const Color(0xFF985307);
      case 'walk_in':
        return const Color(0xFF7C3AED);
      case 'direct':
      default:
        return GinataColors.primary;
    }
  }

  String _formatChannelLabel(String source) {
    switch (source.toLowerCase()) {
      case 'airbnb':
        return 'Airbnb';
      case 'blocked':
        return 'Unavailable';
      case 'booking_com':
        return 'Booking.com';
      case 'phone':
        return 'Phone';
      case 'walk_in':
        return 'Walk-in';
      case 'direct':
      default:
        return 'Direct';
    }
  }

  void _openBookingForRange(
    DateTime checkIn,
    DateTime checkOut, {
    String? propertyId,
  }) async {
    if (_selectedPropertyId == 'all' &&
        propertyId == null &&
        _properties.length > 1) {
      propertyId = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Book a home'),
          children: [
            for (final p in _bookableHomes)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, p['id'].toString()),
                child: Text(p['name']),
              ),
          ],
        ),
      );
      if (!mounted || propertyId == null) return;
    }
    final targetPropId =
        propertyId ??
        (_selectedPropertyId != 'all'
            ? _selectedPropertyId
            : (_properties.isNotEmpty
                  ? _properties.first['id'].toString()
                  : null));
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ManualBookingDialog(
        initialData: {
          if (targetPropId != null) ...{'property_id': targetPropId},
          'check_in_date': DateFormat('yyyy-MM-dd').format(checkIn),
          'check_out_date': DateFormat('yyyy-MM-dd').format(checkOut),
        },
      ),
    );
    if (created == true && mounted) {
      if (targetPropId != null) _selectedPropertyId = targetPropId;
      _selectOnly(checkIn);
      _loadCalendar();
    }
  }

  void _showBookingInspector(dynamic res) {
    if (res['block'] != null) {
      _manageBlock(res['block']);
      return;
    }
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
        .trim();
    final prop = res['property'] ?? {};
    final propName = prop['name'] ?? 'Residence';
    final totalKes = GinataFormatters.formatKES(res['total_amount']);
    final balanceKes = GinataFormatters.formatKES(res['balance_due']);
    final formStatus = res['guest_info_status'] ?? 'pending';
    final isConflict = res['has_conflict'] == true;
    final source = res['booking_source'] ?? 'direct';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: GinataColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: GinataColors.outlineVariantOf(context),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          guestName.isNotEmpty ? guestName : 'Valued Guest',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$propName · ${res['check_in_date']} to ${res['check_out_date']} (${res['number_of_nights'] ?? 1} nights)',
                          style: TextStyle(
                            fontSize: 12,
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: _getChannelColor(source).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _getChannelColor(source).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _formatChannelLabel(source).toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: _getChannelColor(source),
                      ),
                    ),
                  ),
                ],
              ),
              if (isConflict) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: GinataColors.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.warning,
                        size: 14,
                        color: GinataColors.alertTerracotta,
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Authorized Overridden Conflict',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.alertTerracotta,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL BILLED',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              totalKes,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: GinataColors.primaryOf(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'BALANCE DUE',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              balanceKes,
                              style: TextStyle(
                                fontSize: 14,
                                color:
                                    (double.tryParse(
                                              res['balance_due']?.toString() ??
                                                  '0',
                                            ) ??
                                            0) >
                                        0
                                    ? GinataColors.warningOchre
                                    : GinataColors.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GUEST FORM',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formStatus == 'completed'
                                ? '✓ Verified'
                                : 'Pending',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: formStatus == 'completed'
                                  ? GinataColors.secondary
                                  : GinataColors.warningOchre,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: GinataColors.primaryOf(context),
                        foregroundColor: GinataColors.onPrimaryOf(context),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.edit, size: 15),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Edit Booking',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.pop(sheetCtx);
                        final updated = await showDialog<bool>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => ManualBookingDialog(initialData: res),
                        );
                        if (updated == true) _loadCalendar();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.payments_outlined, size: 15),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Payment',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.pop(sheetCtx);
                        final g = res['primary_guest'] ?? {};
                        final gName =
                            '${g['first_name'] ?? ''} ${g['last_name'] ?? ''}'
                                .trim();
                        final paid = await showDialog<bool>(
                          context: context,
                          builder: (_) => PaymentModal(
                            reservationId: res['id'].toString(),
                            suggestedAmount:
                                double.tryParse(
                                  res['balance_due']?.toString() ?? '0',
                                ) ??
                                0,
                            totalAmount:
                                double.tryParse(
                                  res['total_amount']?.toString() ?? '0',
                                ) ??
                                0,
                            amountPaid:
                                double.tryParse(
                                  res['amount_paid']?.toString() ?? '0',
                                ) ??
                                0,
                            balanceDue:
                                double.tryParse(
                                  res['balance_due']?.toString() ?? '0',
                                ) ??
                                0,
                            guestName: gName.isEmpty ? null : gName,
                          ),
                        );
                        if (paid == true) _loadCalendar();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: Icon(
                        Icons.receipt_long,
                        size: 15,
                        color: GinataColors.primaryOf(context),
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Invoice',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                        ),
                      ),
                      onPressed: () async {
                        Navigator.pop(sheetCtx);
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          final inv = await ApiService.createInvoice(
                            res['id'].toString(),
                            {'document_type': 'invoice'},
                          );
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'Invoice ${inv['invoice_number']} ready in Invoice Studio!',
                              ),
                              backgroundColor: GinataColors.primary,
                            ),
                          );
                        } catch (e) {
                          messenger.showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      color: GinataColors.alertTerracotta,
                    ),
                    tooltip: 'Cancel Stay',
                    onPressed: () async {
                      Navigator.pop(sheetCtx);
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('Cancel Reservation?'),
                          content: Text(
                            'Are you sure you want to cancel the confirmed stay for $guestName?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Keep Stay'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: GinataColors.alertTerracotta,
                              ),
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text('Cancel Reservation'),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        try {
                          await ApiService.cancelReservation(
                            res['id'].toString(),
                            reason: 'Cancelled from calendar',
                          );
                        } catch (_) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not verify cancellation. Check the refreshed calendar.',
                                ),
                              ),
                            );
                          }
                        }
                        await _loadCalendar();
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  DateTime get _today => DateUtils.dateOnly(DateTime.now());
  DateTime get _first =>
      DateUtils.dateOnly(_rangeCheckIn ?? _selectedDate ?? _anchorDate);
  DateTime get _until => _rangeCheckOut ?? DateUtils.addDaysToDate(_first, 1);
  ColorScheme get colors => Theme.of(context).colorScheme;

  void _selectOnly(DateTime day) {
    _selectedDate = _anchorDate = DateUtils.dateOnly(day);
    _rangeCheckIn = _rangeCheckOut = null;
  }

  void _pick(DateTime day) {
    setState(() {
      final start = _rangeCheckIn;
      if (day.isBefore(_today)) {
        _selectOnly(day);
      } else if (start == null ||
          _rangeCheckOut != null ||
          day.isBefore(start)) {
        _rangeCheckIn = _selectedDate = day;
        _rangeCheckOut = null;
      } else {
        _rangeCheckOut = DateUtils.addDaysToDate(day, 1);
      }
    });
  }

  void _shift(int step) {
    final next = _activeView == 'Month'
        ? DateTime(_anchorDate.year, _anchorDate.month + step)
        : DateUtils.addDaysToDate(_anchorDate, step * _span);
    setState(() {
      if (_rangeCheckIn != null && _rangeCheckOut == null && step > 0) {
        _anchorDate = next;
      } else {
        _selectOnly(next);
      }
    });
  }

  int get _span => switch (_activeView) {
    'Day' => 1,
    'Week' => 7,
    _ => 14,
  };

  Future<void> _filters() async {
    const sources = {
      'all': 'All channels',
      'airbnb': 'Airbnb',
      'booking_com': 'Booking.com',
      'direct': 'Direct',
      'walk_in': 'Walk-in',
      'phone': 'Phone',
    };
    const statuses = {
      'all': 'Active stays',
      'confirmed': 'Confirmed',
      'checked_in': 'In house',
      'checked_out': 'Checked out',
      'cancelled': 'Cancelled',
      'draft': 'Draft',
    };
    var source = _selectedChannel, status = _selectedStatus;
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          Widget field(
            String title,
            Map<String, String> items,
            String value,
            ValueChanged<String> change,
          ) => DropdownButtonFormField<String>(
            initialValue: value,
            decoration: InputDecoration(labelText: title),
            isExpanded: true,
            items: [
              for (final e in items.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) {
              if (v != null) update(() => change(v));
            },
          );
          return AlertDialog(
            scrollable: true,
            title: const Text('Filter stay details'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'The calendar always shows occupied nights and blocks.',
                ),
                const SizedBox(height: 16),
                field('Channel', sources, source, (v) => source = v),
                const SizedBox(height: 12),
                field('Status', statuses, status, (v) => status = v),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  source = status = 'all';
                  Navigator.pop(ctx, true);
                },
                child: const Text('Reset'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    if (apply == true && mounted) {
      setState(() {
        _selectedChannel = source;
        _selectedStatus = status;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedChannel != 'all' || _selectedStatus != 'all';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendar'),
        actions: [
          IconButton(
            tooltip: 'Filter stays',
            onPressed: _filters,
            icon: Badge(
              isLabelVisible: filtered,
              child: const Icon(Icons.tune),
            ),
          ),
          IconButton(
            tooltip: 'New Booking',
            onPressed: _writing ? null : widget.onNewBooking,
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: _isLoading && (_properties.isEmpty || _loadFailed)
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
          ? Center(
              child: TextButton(
                onPressed: _loadCalendar,
                child: const Text('Could not load calendar. Retry'),
              ),
            )
          : _properties.isEmpty
          ? const Center(child: Text('Add a property to manage your calendar.'))
          : SafeArea(
              top: false,
              child: RefreshIndicator(
                onRefresh: _loadCalendar,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 32),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey(_selectedPropertyId),
                                    initialValue: _selectedPropertyId,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      prefixIcon: Icon(Icons.house_outlined),
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                    ),
                                    items: [
                                      if (_properties.length > 1)
                                        const DropdownMenuItem(
                                          value: 'all',
                                          child: Text('All homes'),
                                        ),
                                      for (final p in _properties)
                                        DropdownMenuItem(
                                          value: p['id'].toString(),
                                          child: Text(
                                            p['name'],
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (id) {
                                      if (id != null) {
                                        setState(() {
                                          _selectedPropertyId = id;
                                          _selectOnly(_first);
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: 6),
                                PopupMenuButton<String>(
                                  tooltip: 'Change calendar view',
                                  initialValue: _activeView,
                                  onSelected: (view) => setState(() {
                                    _activeView = view;
                                    _selectOnly(_first);
                                  }),
                                  itemBuilder: (_) => [
                                    for (final v in [
                                      'Month',
                                      'Week',
                                      'Day',
                                      'Timeline',
                                    ])
                                      PopupMenuItem(value: v, child: Text(v)),
                                  ],
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 13,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Row(
                                      children: [
                                        Text(_activeView),
                                        const Icon(Icons.expand_more),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: 'Previous period',
                                  icon: const Icon(Icons.chevron_left),
                                  onPressed: () => _shift(-1),
                                ),
                                Expanded(
                                  child: Text(
                                    DateFormat(
                                      _activeView == 'Month'
                                          ? 'MMM yyyy'
                                          : 'd MMM yyyy',
                                    ).format(_anchorDate),
                                    textAlign: TextAlign.center,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Next period',
                                  icon: const Icon(Icons.chevron_right),
                                  onPressed: () => _shift(1),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      setState(() => _selectOnly(_today)),
                                  child: const Text('Today'),
                                ),
                              ],
                            ),
                            LayoutBuilder(
                              builder: (context, box) {
                                final calendar = _activeView == 'Month'
                                    ? _month()
                                    : _board();
                                final detail = _details();
                                if (box.maxWidth >= 900) {
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: calendar),
                                      const SizedBox(width: 18),
                                      SizedBox(width: 332, child: detail),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    calendar,
                                    const SizedBox(height: 12),
                                    detail,
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  List<dynamic> _busy(DateTime day, {String? home}) => _reservations
      .where(
        (r) =>
            r['reservation_status'] != 'cancelled' &&
            ((home ?? _selectedPropertyId) == 'all' ||
                r['property_id'] == (home ?? _selectedPropertyId)) &&
            _isDateInRange(day, r['check_in_date'], r['check_out_date']),
      )
      .toList();

  Widget _cell(DateTime day, {String? home}) {
    final entries = _busy(day, home: home);
    final blocked = entries.any((r) => r['block'] != null);
    final booked = entries.any((r) => r['block'] == null);
    final selected = !day.isBefore(_first) && day.isBefore(_until);
    final edge =
        selected &&
        (day == _first || day == DateUtils.addDaysToDate(_until, -1));
    final full = entries.map((r) => r['property_id']).toSet().length;
    final info = [
      if (blocked) 'Blocked',
      if (booked) 'Stay',
      if (entries.isEmpty) 'Open',
    ].join(', ');
    final bg = edge
        ? colors.primary
        : selected
        ? colors.primaryContainer
        : blocked
        ? Color.alphaBlend(colors.error.withValues(alpha: .14), colors.surface)
        : booked
        ? Color.alphaBlend(
            colors.primary.withValues(alpha: .16),
            colors.surface,
          )
        : colors.surface;
    final fg = edge
        ? colors.onPrimary
        : selected
        ? colors.onPrimaryContainer
        : colors.onSurface;
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${DateFormat.yMMMMd().format(day)}, $info${full > 1 ? ', $full homes' : ''}',
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(
            width: day == _today ? 2 : 1,
            color: day == _today ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: InkWell(
          key: ValueKey(
            'night-${home ?? 'month'}-${DateFormat('yyyy-MM-dd').format(day)}',
          ),
          borderRadius: BorderRadius.circular(13),
          onTap: () {
            if (home != null && _selectedPropertyId != home) {
              setState(() {
                _selectedPropertyId = home;
                _rangeCheckIn = _rangeCheckOut = null;
              });
            }
            _pick(day);
          },
          child: ExcludeSemantics(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  style: TextStyle(
                    color: fg,
                    fontWeight: day == _today || selected
                        ? FontWeight.w900
                        : FontWeight.w500,
                    decoration: blocked && home != null
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                SizedBox(
                  height: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (blocked) Icon(Icons.block, size: 13, color: fg),
                      if (booked) Icon(Icons.bed, size: 14, color: fg),
                      if (!blocked && !booked && day == _today)
                        Icon(Icons.circle, size: 6, color: fg),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _legend() => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final item in [
          (Icons.bed, 'Stay'),
          (Icons.block, 'Block'),
          (Icons.circle, 'Today'),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(item.$1, size: 14),
              const SizedBox(width: 4),
              Text(item.$2, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
      ],
    ),
  );

  Widget _month() {
    final month = DateTime(_anchorDate.year, _anchorDate.month);
    final offset = month.weekday - 1;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    return Column(
      children: [
        Row(
          children: [
            for (final day in ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'])
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var week = 0; week * 7 < count + offset; week++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: MediaQuery.sizeOf(context).width >= 900
                            ? 68
                            : 48,
                      ),
                      child:
                          week * 7 + i < offset ||
                              week * 7 + i >= count + offset
                          ? null
                          : _cell(
                              DateTime(
                                month.year,
                                month.month,
                                week * 7 + i - offset + 1,
                              ),
                            ),
                    ),
                  ),
                ),
            ],
          ),
        _legend(),
      ],
    );
  }

  Widget _board() {
    final days = List.generate(
      _span,
      (i) => DateUtils.addDaysToDate(DateUtils.dateOnly(_anchorDate), i),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Tap a night to focus on that home.'),
        for (final p in _filteredProperties) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              p['name'],
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final day in days)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: SizedBox(
                      width: 59,
                      child: Column(
                        children: [
                          Text(DateFormat('E').format(day)),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 55),
                            child: _cell(day, home: p['id']),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        _legend(),
      ],
    );
  }

  bool _overlaps(dynamic r) =>
      DateTime.parse(r['check_in_date']).isBefore(_until) &&
      DateTime.parse(r['check_out_date']).isAfter(_first);
  // A hold closes all units. A stay may still leave other units available.
  List<dynamic> get _bookableHomes {
    final closed = _reservations
        .where((r) => r['block'] != null && _overlaps(r))
        .map((r) => r['property_id'])
        .toSet();
    return _filteredProperties.where((p) => !closed.contains(p['id'])).toList();
  }

  List<dynamic> get _openForHold {
    final occupied = _reservations
        .where((r) => r['reservation_status'] != 'cancelled' && _overlaps(r))
        .map((r) => r['property_id'])
        .toSet();
    return _filteredProperties
        .where((p) => !occupied.contains(p['id']))
        .toList();
  }

  Widget _details() {
    final last = DateUtils.addDaysToDate(_until, -1);
    final nights = DateTime.utc(
      _until.year,
      _until.month,
      _until.day,
    ).difference(DateTime.utc(_first.year, _first.month, _first.day)).inDays;

    final visible = _filteredReservations.where(_overlaps).toList();
    final busy = _reservations
        .where(
          (r) =>
              r['reservation_status'] != 'cancelled' &&
              (_selectedPropertyId == 'all' ||
                  r['property_id'] == _selectedPropertyId) &&
              _overlaps(r),
        )
        .toList();
    final excluded = busy.where((r) => !visible.contains(r)).length;
    final openHomes = _openForHold;
    final past = _first.isBefore(_today);
    final fmt = DateFormat('d MMM');
    final title = _first == last
        ? DateFormat('EEE, d MMM').format(_first)
        : '${fmt.format(_first)} – ${fmt.format(last)}';
    return Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (_rangeCheckIn != null)
                  TextButton(
                    onPressed: () => setState(() => _selectOnly(_first)),
                    child: const Text('Clear'),
                  ),
              ],
            ),
            if (!past)
              Text(
                _rangeCheckIn == null
                    ? 'Tap the first and last nights, or block a single night.'
                    : _rangeCheckOut == null
                    ? 'Tap the last night to extend your selection.'
                    : "$nights ${nights == 1 ? 'night' : 'nights'} · Checkout ${fmt.format(_until)}",
              ),
            if (past) const Text('New blocks must start today or later.'),
            if (!past) ...[
              if (_selectedPropertyId == 'all' && _rangeCheckIn != null)
                Text(
                  '${openHomes.length} of ${_properties.length} homes can be blocked.',
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 5,
                children: [
                  FilledButton.icon(
                    icon: const Icon(Icons.block, size: 18),
                    label: const Text('Block nights'),
                    onPressed:
                        _writing || (_rangeCheckIn != null && openHomes.isEmpty)
                        ? null
                        : () => _manageBlock(),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Book'),
                    onPressed: _writing || _bookableHomes.isEmpty
                        ? null
                        : () => _openBookingForRange(_first, _until),
                  ),
                ],
              ),
              if (_writing) const Text('Updating calendar…'),
              if (_rangeCheckIn != null && openHomes.isEmpty)
                const Text(
                  'A stay or block overlaps these nights. Choose a different range.',
                ),
            ],
            if (excluded > 0)
              Text(
                '$excluded hidden by stay filters. Occupancy is still shown.',
              ),
            for (final r in visible) _event(r),
          ],
        ),
      ),
    );
  }

  Widget _event(dynamic r) {
    final block = r['block'];
    final guest = r['primary_guest'] ?? {};
    final person = "${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}"
        .trim();
    final name =
        r['property']?['name'] ??
        _properties.firstWhere(
          (p) => p['id'] == r['property_id'],
          orElse: () => {'name': 'Property'},
        )['name'];
    final manual = block?['source'] == 'manual';
    final start = DateTime.parse(r['check_in_date']);
    final end = DateTime.parse(r['check_out_date']);
    final fmt = DateFormat('d MMM');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text(
          block == null
              ? (person.isEmpty ? 'Guest' : person)
              : manual
              ? 'Blocked'
              : 'Channel block',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(
          '$name · ${block != null ? (manual ? 'Manual' : block['source']) : _formatChannelLabel(r['booking_source'] ?? 'direct')}',
        ),
        Text(
          '${fmt.format(start)} – ${fmt.format(block == null ? end : DateUtils.addDaysToDate(end, -1))}${block == null ? ' checkout' : ' inclusive'}',
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: Icon(manual ? Icons.lock_open : Icons.visibility_outlined),
            label: Text(manual ? 'Unblock' : 'View'),
            onPressed: _writing || (manual && !end.isAfter(_today))
                ? null
                : () => _showBookingInspector(r),
          ),
        ),
      ],
    );
  }
}
