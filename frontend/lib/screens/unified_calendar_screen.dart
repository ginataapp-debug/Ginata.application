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

  const UnifiedCalendarScreen({super.key, required this.onNewBooking, this.refreshVersion = 0});

  @override
  State<UnifiedCalendarScreen> createState() => _UnifiedCalendarScreenState();
}

class _UnifiedCalendarScreenState extends State<UnifiedCalendarScreen> {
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

  Future<void> _loadCalendar() async {
    final version = ++_loadVersion;
    setState(() => _isLoading = true);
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
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _loadFailed = true;
        _isLoading = false;
      });
    }
  }

  Future<void> _manageBlock([Map? block]) async {
    if (await manageHold(context, _filteredProperties,
        _rangeCheckIn ?? _selectedDate ?? _anchorDate,
        end: _rangeCheckOut, block: block) && mounted) {
      _rangeCheckIn = _rangeCheckOut = null;
      await _loadCalendar();
    }
  }

  List<dynamic> get _filteredReservations {
    return _reservations.where((r) {
      if (r['block'] != null) {
        return _selectedPropertyId == 'all' || r['property_id'] == _selectedPropertyId;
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

  dynamic _findReservationForDate(String propertyId, DateTime day) {
    for (final r in _filteredReservations) {
      if (r['property_id'].toString() == propertyId) {
        if (_isDateInRange(day, r['check_in_date'], r['check_out_date'])) {
          return r;
        }
      }
    }
    return null;
  }

  List<dynamic> _getBookingsOnDate(DateTime d) {
    return _filteredReservations.where((r) {
      return _isDateInRange(d, r['check_in_date'], r['check_out_date']);
    }).toList();
  }

  Color _getChannelColor(String source) {
    switch (source.toLowerCase()) {
      case 'blocked':
        return GinataColors.warningOchre;
      case 'airbnb':
        return const Color(0xFFFF5A5F);
      case 'booking_com':
        return const Color(0xFF003580);
      case 'phone':
        return const Color(0xFFD97706);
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
    if (created == true) {
      _loadCalendar();
    }
  }

  void _openBookingForPropertyDate(String propertyId, DateTime date) async {
    _openBookingForRange(
      date,
      date.add(const Duration(days: 2)),
      propertyId: propertyId,
    );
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
                        await ApiService.cancelReservation(
                          res['id'].toString(),
                          reason: 'Cancelled from calendar',
                        );
                        _loadCalendar();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(
          'Calendar',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          IconButton(tooltip: 'Block dates', icon: const Icon(Icons.event_busy_outlined),
            onPressed: _isLoading || _loadFailed || _filteredProperties.isEmpty ? null : () => _manageBlock()),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              icon: Icon(
                Icons.add_circle,
                color: GinataColors.primaryOf(context),
                size: 28,
              ),
              tooltip: 'New Booking',
              onPressed: widget.onNewBooking,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : _loadFailed
          ? Center(child: TextButton(onPressed: _loadCalendar, child: const Text('Could not load calendar. Retry')))
          : Column(
              children: [
                // Clean Single Navigation & Header Card
                _buildHeaderControlBar(),

                // Calendar Body (Month, Week, Day or Timeline)
                Expanded(
                  child: switch (_activeView) {
                    'Month' => _buildMonthView(),
                    'Week' => _buildTimelineView(dayCount: 7),
                    'Day' => _buildTimelineView(dayCount: 1),
                    _ => _buildTimelineView(),
                  },
                ),
              ],
            ),
    );
  }

  void _shiftCalendarAnchor(int direction) {
    setState(() {
      switch (_activeView) {
        case 'Month':
          _anchorDate = DateTime(
            _anchorDate.year,
            _anchorDate.month + direction,
            1,
          );
        case 'Day':
          _anchorDate = _anchorDate.add(Duration(days: direction));
        default:
          _anchorDate = _anchorDate.add(Duration(days: 7 * direction));
      }
    });
  }

  Widget _buildHeaderControlBar() {
    final DateTime weekStart = _anchorDate.subtract(
      Duration(days: _anchorDate.weekday % 7),
    );
    final headerLabel = switch (_activeView) {
      'Month' => DateFormat('MMMM yyyy').format(_anchorDate),
      'Week' =>
        '${DateFormat('d MMM').format(weekStart)} – '
            '${DateFormat('d MMM yyyy').format(weekStart.add(const Duration(days: 6)))}',
      'Day' => DateFormat('EEE, d MMM yyyy').format(_anchorDate),
      _ => DateFormat('MMMM yyyy').format(_anchorDate),
    };

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        children: [
          // Row 1: Date selector + Today button + View switcher
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.chevron_left,
                        size: 22,
                        color: GinataColors.primaryOf(context),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => _shiftCalendarAnchor(-1),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        headerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(
                        Icons.chevron_right,
                        size: 22,
                        color: GinataColors.primaryOf(context),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => _shiftCalendarAnchor(1),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => setState(() {
                        _anchorDate = DateTime.now();
                        _selectedDate = DateTime.now();
                      }),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: GinataColors.secondaryContainer.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Today',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Choose calendar view',
                initialValue: _activeView,
                onSelected: (value) => setState(() => _activeView = value),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'Month', child: Text('Month view')),
                  PopupMenuItem(value: 'Week', child: Text('Week view')),
                  PopupMenuItem(value: 'Day', child: Text('Day view')),
                  PopupMenuItem(
                    value: 'Timeline',
                    child: Text('14-day timeline'),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: GinataColors.surfaceContainerHighOf(context),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_view_month_outlined,
                        size: 14,
                        color: GinataColors.primaryOf(context),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _activeView,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                      Icon(
                        Icons.arrow_drop_down,
                        size: 16,
                        color: GinataColors.primaryOf(context),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Row 2: Property Filter Dropdown & Channel Dropdown
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: GinataColors.surfaceSubduedOf(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: GinataColors.outlineVariantOf(
                        context,
                      ).withValues(alpha: 0.4),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedPropertyId,
                      isDense: true,
                      isExpanded: true,
                      icon: const Icon(Icons.arrow_drop_down, size: 18),
                      style: TextStyle(
                        fontSize: 12,
                        color: GinataColors.textPrimaryOf(context),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'all',
                          child: Text(
                            'All Properties',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        ..._properties.map(
                          (p) => DropdownMenuItem(
                            value: p['id'].toString(),
                            child: Text(
                              p['name'] ?? 'Property',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (val) =>
                          setState(() => _selectedPropertyId = val ?? 'all'),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: GinataColors.surfaceSubduedOf(context),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: GinataColors.outlineVariantOf(
                        context,
                      ).withValues(alpha: 0.4),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _selectedChannel,
                      isDense: true,
                      isExpanded: true,
                      icon: const Icon(Icons.filter_list, size: 16),
                      style: TextStyle(
                        fontSize: 12,
                        color: GinataColors.textPrimaryOf(context),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'all',
                          child: Text(
                            'All Channels',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'direct',
                          child: Text(
                            'Direct (KES)',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'airbnb',
                          child: Text('Airbnb', style: TextStyle(fontSize: 12)),
                        ),
                        DropdownMenuItem(
                          value: 'booking_com',
                          child: Text(
                            'Booking.com',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'walk_in',
                          child: Text(
                            'Walk-in',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'phone',
                          child: Text('Phone', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _selectedChannel = v ?? 'all'),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Row 3: Booking status filters
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in const {
                  'all': 'Active',
                  'confirmed': 'Confirmed',
                  'checked_in': 'In house',
                  'checked_out': 'Checked out',
                  'draft': 'Draft',
                  'cancelled': 'Cancelled',
                }.entries) ...[
                  ChoiceChip(
                    label: Text(
                      entry.value,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: _selectedStatus == entry.key
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: _selectedStatus == entry.key
                            ? Colors.white
                            : GinataColors.primary,
                      ),
                    ),
                    selected: _selectedStatus == entry.key,
                    selectedColor: GinataColors.primary,
                    backgroundColor: GinataColors.surfaceSubduedOf(context),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    onSelected: (_) =>
                        setState(() => _selectedStatus = entry.key),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Row 4: Compact Channel Color Legend
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildLegendItem('Direct', GinataColors.primary),
                const SizedBox(width: 12),
                _buildLegendItem('Airbnb', const Color(0xFFFF5A5F)),
                const SizedBox(width: 12),
                _buildLegendItem('Booking.com', const Color(0xFF003580)),
                const SizedBox(width: 12),
                _buildLegendItem('Phone/Walk-in', const Color(0xFF7C3AED)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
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
            fontSize: 10,
            color: GinataColors.textSecondaryOf(context),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // ==========================================
  // INTERACTIVE MONTH VIEW WITH RANGE SELECTION
  // ==========================================
  Widget _buildMonthView() {
    final year = _anchorDate.year;
    final month = _anchorDate.month;
    final firstDayOfMonth = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final startWeekday = firstDayOfMonth.weekday % 7; // Sunday = 0

    final desktop = MediaQuery.sizeOf(context).width >= 1060;
    final calendar = Column(
      children: [
        // Weekday header with clear typography
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: ['SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT'].map((
              w,
            ) {
              return Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: GinataColors.secondaryOf(context),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const Divider(height: 1),

        // Month Grid
        Expanded(
          flex: 5,
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              mainAxisExtent: desktop ? 66 : 58,
            ),
            itemCount: startWeekday + daysInMonth,
            itemBuilder: (ctx, idx) {
              if (idx < startWeekday) return const SizedBox();

              final dayNum = idx - startWeekday + 1;
              final curDate = DateTime(year, month, dayNum);
              final isToday =
                  curDate.day == DateTime.now().day &&
                  curDate.month == DateTime.now().month &&
                  curDate.year == DateTime.now().year;

              final activeBookings = _getBookingsOnDate(curDate);
              final hasBooking = activeBookings.isNotEmpty;

              // Check if date is in selected check-in / check-out range
              final isCheckIn =
                  _rangeCheckIn != null &&
                  _rangeCheckIn!.year == curDate.year &&
                  _rangeCheckIn!.month == curDate.month &&
                  _rangeCheckIn!.day == curDate.day;

              final isCheckOut =
                  _rangeCheckOut != null &&
                  _rangeCheckOut!.year == curDate.year &&
                  _rangeCheckOut!.month == curDate.month &&
                  _rangeCheckOut!.day == curDate.day;

              final isInRange =
                  _rangeCheckIn != null &&
                  _rangeCheckOut != null &&
                  curDate.isAfter(_rangeCheckIn!) &&
                  curDate.isBefore(_rangeCheckOut!);

              final isSelectedSingle =
                  _selectedDate != null &&
                  _rangeCheckIn == null &&
                  _selectedDate!.year == curDate.year &&
                  _selectedDate!.month == curDate.month &&
                  _selectedDate!.day == curDate.day;

              Color cellBg = Colors.white;
              Border? cellBorder;

              if (isCheckIn || isCheckOut) {
                cellBg = GinataColors.primary;
              } else if (isInRange) {
                cellBg = GinataColors.secondaryContainer.withValues(alpha: 0.5);
              } else if (hasBooking) {
                cellBg = Colors.white;
                cellBorder = Border.all(
                  color: _getChannelColor(
                    activeBookings.first['booking_source'] ?? 'direct',
                  ).withValues(alpha: 0.6),
                  width: 1.2,
                );
              } else if (isToday) {
                cellBg = GinataColors.secondaryContainer.withValues(alpha: 0.2);
                cellBorder = Border.all(
                  color: GinataColors.primaryOf(context),
                  width: 1.5,
                );
              } else if (isSelectedSingle) {
                cellBorder = Border.all(
                  color: GinataColors.secondaryOf(context),
                  width: 1.5,
                );
              } else {
                cellBorder = Border.all(color: Colors.grey.shade200);
              }

              return Semantics(
                label: DateFormat.yMMMMEEEEd().format(curDate),
                selected: isCheckIn || isCheckOut || isInRange,
                child: InkWell(
                onTap: () {
                  setState(() {
                    if (_rangeCheckIn == null ||
                        (_rangeCheckIn != null && _rangeCheckOut != null)) {
                      // First tap: Select check-in date
                      _rangeCheckIn = curDate;
                      _rangeCheckOut = null;
                      _selectedDate = curDate;
                    } else if (_rangeCheckIn != null &&
                        _rangeCheckOut == null) {
                      // Second tap: Select check-out date
                      if (curDate.isAfter(_rangeCheckIn!)) {
                        _rangeCheckOut = curDate;
                      } else {
                        // If tapped earlier date, make it the new check-in
                        _rangeCheckIn = curDate;
                        _rangeCheckOut = null;
                      }
                      _selectedDate = curDate;
                    }
                  });
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cellBg,
                    borderRadius: BorderRadius.circular(10),
                    border: cellBorder,
                    boxShadow: hasBooking
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Day Number & Status Dot
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            dayNum.toString(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday || isCheckIn || isCheckOut
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: isCheckIn || isCheckOut
                                  ? Colors.white
                                  : (isToday
                                        ? GinataColors.primary
                                        : GinataColors.textPrimaryOf(context)),
                            ),
                          ),
                          if (hasBooking && !isCheckIn && !isCheckOut)
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: _getChannelColor(
                                  activeBookings.first['booking_source'] ??
                                      'direct',
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),

                      // Range Marker or Booking Pill
                      if (isCheckIn)
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'IN',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else if (isCheckOut)
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'OUT',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        )
                      else if (hasBooking)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: _getChannelColor(
                              activeBookings.first['booking_source'] ??
                                  'direct',
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              activeBookings.length > 1
                                  ? '${activeBookings.length} entries'
                                  : (activeBookings
                                            .first['primary_guest']?['first_name'] ??
                                        'Stay'),
                              style: const TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 6),
                    ],
                  ),
                ),
              ));
            },
          ),
        ),

      ],
    );
    final inspector = SingleChildScrollView(child: _buildDateInspectorPanel());
    if (desktop) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: calendar),
            SizedBox(width: 318, child: inspector),
          ]),
        ),
      );
    }
    return Column(children: [
      Expanded(child: calendar),
      ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .28), child: inspector),
    ]);
  }

  // ==========================================
  // DATE INSPECTOR & ACTIONS PANEL
  // ==========================================
  Widget _buildDateInspectorPanel() {
    final hasRange = _rangeCheckIn != null && _rangeCheckOut != null;
    final singleDate = _selectedDate ?? _rangeCheckIn ?? DateTime.now();

    final bookingsOnSelected = _getBookingsOnDate(singleDate);
    final rangeNights = hasRange
        ? _rangeCheckOut!.difference(_rangeCheckIn!).inDays
        : 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Range Selected Banner OR Selected Date Header
          if (hasRange) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.date_range,
                        size: 18,
                        color: GinataColors.primaryOf(context),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${DateFormat('MMM d').format(_rangeCheckIn!)} → ${DateFormat('MMM d').format(_rangeCheckOut!)} ($rangeNights night${rangeNights > 1 ? "s" : ""})',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: GinataColors.primaryOf(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    _rangeCheckIn = null;
                    _rangeCheckOut = null;
                  }),
                  child: const Text(
                    'Reset',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: GinataColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: Text(
                  'Book Stay for $rangeNights Night${rangeNights > 1 ? "s" : ""}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                onPressed: () =>
                    _openBookingForRange(_rangeCheckIn!, _rangeCheckOut!),
              ),
            ),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.event,
                      size: 16,
                      color: GinataColors.secondaryOf(context),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      DateFormat('EEE, MMM d, yyyy').format(singleDate),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                  ],
                ),
                if (_rangeCheckIn != null && _rangeCheckOut == null)
                  Text(
                    'Tap checkout date',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: GinataColors.secondaryOf(context),
                    ),
                  )
                else
                  Text(
                    bookingsOnSelected.isNotEmpty
                        ? '${bookingsOnSelected.length} ${bookingsOnSelected.length == 1 ? 'entry' : 'entries'}'
                        : 'Available',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: bookingsOnSelected.isNotEmpty
                          ? GinataColors.primary
                          : GinataColors.secondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Stays on selected day
            if (bookingsOnSelected.isNotEmpty) ...[
              ...bookingsOnSelected.map((b) {
                final guest = b['primary_guest'] ?? {};
                final guestName =
                    '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
                        .trim();
                final prop = b['property'] ?? {};
                final propName = prop['name'] ?? 'Estate';
                final source = b['booking_source'] ?? 'direct';

                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: GinataColors.surfaceSubduedOf(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: _getChannelColor(source).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 36,
                        decoration: BoxDecoration(
                          color: _getChannelColor(source),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              guestName.isNotEmpty ? guestName : 'Valued Guest',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '$propName · ${_formatChannelLabel(source)}',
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
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: GinataColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        onPressed: () => _showBookingInspector(b),
                        child: const Text(
                          'View',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.add, size: 15),
                      label: Text(
                        'Book for ${DateFormat('MMM d').format(singleDate)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _openBookingForRange(
                        singleDate,
                        singleDate.add(const Duration(days: 2)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  // ==========================================
  // HORIZONTALLY SCROLLABLE TIMELINE VIEW
  // ==========================================
  Widget _buildTimelineView({int dayCount = 14}) {
    final startDay = switch (dayCount) {
      1 => _anchorDate,
      7 => _anchorDate.subtract(Duration(days: _anchorDate.weekday % 7)),
      _ => _anchorDate.subtract(const Duration(days: 2)),
    };
    final days = List.generate(
      dayCount,
      (i) => startDay.add(Duration(days: i)),
    );

    if (_filteredProperties.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.domain_disabled_outlined,
                size: 48,
                color: GinataColors.outlineVariantOf(context),
              ),
              const SizedBox(height: 12),
              Text(
                'No Estates in Calendar',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Add a property in Estates to view multi-day room availability.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 90),
      itemCount: _filteredProperties.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (ctx, idx) {
        final prop = _filteredProperties[idx];
        final propId = prop['id'].toString();

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: GinataColors.surfaceOf(context),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: GinataColors.outlineVariantOf(
                context,
              ).withValues(alpha: 0.4),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Property Name & Quick Book Button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: GinataColors.secondaryOf(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            prop['name'] ?? 'Estate',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _openBookingForPropertyDate(propId, startDay),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: GinataColors.secondaryContainer.withValues(
                          alpha: 0.5,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add,
                            size: 13,
                            color: GinataColors.primaryOf(context),
                          ),
                          SizedBox(width: 2),
                          Text(
                            'Book',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Horizontally Scrollable day tape
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: days.map((d) {
                    final booking = _findReservationForDate(propId, d);
                    final isToday =
                        d.day == DateTime.now().day &&
                        d.month == DateTime.now().month &&
                        d.year == DateTime.now().year;

                    return Container(
                      width: 62,
                      margin: const EdgeInsets.only(right: 6),
                      child: Column(
                        children: [
                          // Day Header
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            decoration: BoxDecoration(
                              color: isToday
                                  ? GinataColors.primary
                                  : GinataColors.surfaceSubduedOf(context),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(8),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Column(
                              children: [
                                Text(
                                  DateFormat('E').format(d).toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: isToday
                                        ? Colors.white70
                                        : GinataColors.textSecondaryOf(context),
                                  ),
                                ),
                                Text(
                                  d.day.toString(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isToday
                                        ? Colors.white
                                        : GinataColors.textPrimaryOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Slot: Booked or Open
                          if (booking != null) ...[
                            Builder(
                              builder: (context) {
                                final guest = booking['primary_guest'] ?? {};
                                final guestName = '${guest['first_name'] ?? ''}'
                                    .trim();
                                final source =
                                    booking['booking_source'] ?? 'direct';
                                final channelColor = _getChannelColor(source);
                                final isCheckIn =
                                    booking['check_in_date'] ==
                                    DateFormat('yyyy-MM-dd').format(d);

                                return InkWell(
                                  onTap: () => _showBookingInspector(booking),
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(8),
                                  ),
                                  child: Container(
                                    height: 52,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: channelColor.withValues(
                                        alpha: 0.9,
                                      ),
                                      borderRadius: const BorderRadius.vertical(
                                        bottom: Radius.circular(8),
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            isCheckIn && booking['block'] == null
                                                ? '▶ ARRIVAL'
                                                : (guestName.isNotEmpty
                                                      ? guestName
                                                      : 'Booked'),
                                            style: const TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(
                                              alpha: 0.2,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              _formatChannelLabel(
                                                source,
                                              ).toUpperCase(),
                                              style: const TextStyle(
                                                fontSize: 7.5,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ] else ...[
                            InkWell(
                              onTap: () =>
                                  _openBookingForPropertyDate(propId, d),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(8),
                              ),
                              child: Container(
                                height: 52,
                                decoration: BoxDecoration(
                                  color: GinataColors.surfaceSubduedOf(context),
                                  borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(8),
                                  ),
                                  border: Border.all(
                                    color: Colors.grey.shade200,
                                  ),
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.add,
                                    size: 16,
                                    color: Colors.grey,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
