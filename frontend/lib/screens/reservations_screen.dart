import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/ginata_theme.dart';
import '../services/api_service.dart';
import '../widgets/workspace_refresh.dart';
import 'manual_booking_dialog.dart';
import 'payment_modal.dart';

class ReservationsScreen extends StatefulWidget {
  final VoidCallback onOpenNewBooking;

  const ReservationsScreen({super.key, required this.onOpenNewBooking});

  @override
  State<ReservationsScreen> createState() => _ReservationsScreenState();
}

class _ReservationsScreenState extends State<ReservationsScreen>
    with WorkspaceRefreshState<ReservationsScreen> {
  int _loadGeneration = 0;
  bool _hasLoaded = false;

  @override
  Future<void> refreshWorkspace() => _loadReservations(background: true);

  List<dynamic> _reservations = [];
  bool _isLoading = true;
  String _selectedFilter = 'all';
  String _searchQuery = '';
  DateTimeRange? _dateRange;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadReservations();
  }

  Future<void> _loadReservations({bool background = false}) async {
    final load = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _isLoading = !background || !_hasLoaded;
        _loadError = null;
      });
    }
    try {
      final status = _selectedFilter == 'all' ? null : _selectedFilter;
      final res = await ApiService.fetchReservations(statusFilter: status);
      if (!mounted || load != _loadGeneration) return;
      setState(() {
        _reservations = res;
        _hasLoaded = true;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || load != _loadGeneration) return;
      setState(() {
        _loadError = background && _hasLoaded ? null : error.toString();
        _isLoading = false;
      });
    }
  }

  List<dynamic> get _visibleReservations {
    final query = _searchQuery.trim().toLowerCase();
    return _reservations.where((reservation) {
      if (reservation is! Map) return false;
      final guest = reservation['primary_guest'] is Map
          ? reservation['primary_guest'] as Map
          : const {};
      final property = reservation['property'] is Map
          ? reservation['property'] as Map
          : const {};
      final unit = reservation['unit'] is Map
          ? reservation['unit'] as Map
          : const {};
      if (query.isNotEmpty) {
        final searchable = [
          guest['first_name'],
          guest['last_name'],
          guest['email'],
          guest['phone'],
          property['name'],
          unit['name'],
          reservation['booking_reference'],
          reservation['booking_source'],
        ].whereType<Object>().join(' ').toLowerCase();
        if (!searchable.contains(query)) return false;
      }

      final range = _dateRange;
      if (range == null) return true;
      final checkIn = DateTime.tryParse(
        reservation['check_in_date']?.toString() ?? '',
      );
      final checkOut = DateTime.tryParse(
        reservation['check_out_date']?.toString() ?? '',
      );
      if (checkIn == null || checkOut == null) return false;
      final rangeStart = DateTime(
        range.start.year,
        range.start.month,
        range.start.day,
      );
      final rangeEndExclusive = DateTime(
        range.end.year,
        range.end.month,
        range.end.day,
      ).add(const Duration(days: 1));
      return checkIn.isBefore(rangeEndExclusive) &&
          checkOut.isAfter(rangeStart);
    }).toList();
  }

  bool get _hasActiveFilters =>
      _selectedFilter != 'all' ||
      _searchQuery.trim().isNotEmpty ||
      _dateRange != null;

  Future<void> _selectDateRange() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _dateRange,
      helpText: 'FILTER STAYS BY DATE',
    );
    if (range != null && mounted) setState(() => _dateRange = range);
  }

  void _showReservationDetails(Map<String, dynamic> res) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReservationDetailsPage(
          reservation: res,
          onRefresh: _loadReservations,
        ),
      ),
    );
    if (mounted) _loadReservations();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reservations'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadReservations,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('New Booking', style: TextStyle(fontSize: 12)),
              onPressed: () async {
                final created = await showDialog<bool>(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const ManualBookingDialog(),
                );
                if (created == true) _loadReservations();
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                _buildFilterChip('All Stays', 'all'),
                _buildFilterChip('Confirmed', 'confirmed'),
                _buildFilterChip('Draft', 'draft'),
                _buildFilterChip('Checked In', 'checked_in'),
                _buildFilterChip('Departed', 'checked_out'),
                _buildFilterChip('Cancelled', 'cancelled'),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Search guest, property, or reference',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () =>
                                  setState(() => _searchQuery = ''),
                              icon: const Icon(Icons.close, size: 18),
                            ),
                      isDense: true,
                      filled: true,
                      fillColor: GinataColors.surfaceOf(context),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _selectDateRange,
                  icon: const Icon(Icons.date_range, size: 16),
                  label: Text(
                    _dateRange == null
                        ? 'Dates'
                        : '${DateFormat('d MMM').format(_dateRange!.start)} – ${DateFormat('d MMM').format(_dateRange!.end)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_dateRange != null)
                  IconButton(
                    tooltip: 'Clear date filter',
                    onPressed: () => setState(() => _dateRange = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
          ),
          if (_dateRange != null || _searchQuery.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_visibleReservations.length} matching stay${_visibleReservations.length == 1 ? '' : 's'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),

          // Reservation List
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      color: GinataColors.primaryOf(context),
                    ),
                  )
                : _loadError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.cloud_off_outlined,
                          size: 42,
                          color: GinataColors.alertTerracotta,
                        ),
                        const SizedBox(height: 8),
                        const Text('Could not load reservations'),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            _loadError!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _loadReservations,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : _visibleReservations.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.hotel_outlined,
                          size: 48,
                          color: GinataColors.outlineOf(context),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          !_hasActiveFilters
                              ? 'No reservations recorded yet'
                              : 'No stays match these filters',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          !_hasActiveFilters
                              ? 'Create a direct booking or sync Airbnb & Booking.com channels.'
                              : 'Try a different search, date range, or status.',
                          style: TextStyle(
                            fontSize: 12,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        if (_hasActiveFilters)
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _searchQuery = '';
                                _dateRange = null;
                                _selectedFilter = 'all';
                              });
                              _loadReservations();
                            },
                            child: const Text('Clear filters'),
                          )
                        else
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: GinataColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text(
                              'Create First Booking',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            onPressed: widget.onOpenNewBooking,
                          ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadReservations,
                    color: GinataColors.primaryOf(context),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                      itemCount: _visibleReservations.length,
                      itemBuilder: (ctx, idx) =>
                          _buildReservationCard(_visibleReservations[idx]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String filterKey) {
    final isSelected = _selectedFilter == filterKey;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: GinataColors.primary,
        backgroundColor: GinataColors.surfaceContainerHighOf(context),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          color: isSelected
              ? Colors.white
              : GinataColors.textPrimaryOf(context),
        ),
        shape: const StadiumBorder(),
        onSelected: (val) {
          setState(() => _selectedFilter = filterKey);
          _loadReservations();
        },
      ),
    );
  }

  Widget _buildReservationCard(dynamic res) {
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
        .trim();
    final guestPhone = (guest['phone'] ?? '').toString();
    final guestEmail = (guest['email'] ?? '').toString();
    final prop = res['property'] ?? {};
    final propName = prop['name'] ?? 'Residence';
    final unit = res['unit'] ?? {};
    final unitName = unit['name'] ?? '';
    final source = (res['booking_source'] ?? 'direct').toString().toUpperCase();
    final payStatus = res['payment_status'] ?? 'unpaid';
    final formStatus = res['guest_info_status'] ?? 'pending';
    final totalKes = GinataFormatters.formatKES(res['total_amount']);
    final balanceKes = GinataFormatters.formatKES(res['balance_due']);
    final hasConflict = res['has_conflict'] == true;
    final hasAgent = res['has_agent'] == true;
    final sourceColor = source.contains('AIRBNB')
        ? const Color(0xFFFF5A5F)
        : source.contains('BOOKING')
        ? const Color(0xFF003580)
        : GinataColors.primary;
    final formLabel = formStatus == 'completed'
        ? 'Form Verified'
        : formStatus == 'needs_review'
        ? 'Needs Review'
        : 'Form Pending';
    final formColor = formStatus == 'completed'
        ? GinataColors.primary
        : formStatus == 'needs_review'
        ? GinataColors.warningOchre
        : GinataColors.textSecondaryOf(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        onTap: () => _showReservationDetails(res as Map<String, dynamic>),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Guest (flexible) + Channel Tag (fixed)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: GinataColors.primaryContainer,
                    child: Text(
                      guestName.isNotEmpty ? guestName[0] : 'G',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          guestName.isEmpty ? 'Guest' : guestName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          unitName.isNotEmpty
                              ? '$propName • $unitName'
                              : propName,
                          style: TextStyle(
                            fontSize: 12,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: sourceColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      source,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: sourceColor,
                      ),
                    ),
                  ),
                ],
              ),

              // Status badges row (agent / conflict) — wraps instead of overflowing
              if (hasAgent || hasConflict) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (hasAgent)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF7C3AED,
                          ).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(
                              0xFF7C3AED,
                            ).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.support_agent,
                              size: 11,
                              color: Color(0xFF7C3AED),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'Agent: ${res['agent_name'] ?? 'Broker'} • ${res['agent_commission_percent'] ?? 0}%',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF7C3AED),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (hasConflict)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: GinataColors.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 11,
                              color: GinataColors.alertTerracotta,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'OVERRIDDEN CONFLICT',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: GinataColors.alertTerracotta,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Dates & Nights (date text flexes, guests stay fixed)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: GinataColors.secondaryOf(context),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${res['check_in_date']} → ${res['check_out_date']}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: GinataColors.textPrimaryOf(context),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${res['number_of_nights']} nts',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.secondaryOf(context),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 14,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: GinataColors.outlineVariantOf(context),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 13,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${res['number_of_guests']}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Guest contact (informative, ellipsized so it never sticks out)
              if (guestPhone.isNotEmpty || guestEmail.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      guestPhone.isNotEmpty
                          ? Icons.phone_outlined
                          : Icons.email_outlined,
                      size: 13,
                      color: GinataColors.textMutedOf(context),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        [
                          guestPhone,
                          guestEmail,
                        ].where((e) => e.isNotEmpty).join('  •  '),
                        style: TextStyle(
                          fontSize: 11,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),

              // Bottom Row: Financials (flex) + Form pill (flex) + chevron
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          totalKes,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.primaryOf(context),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (hasAgent && res['net_host_amount'] != null)
                          Text(
                            'Net host: ${GinataFormatters.formatKES(res['net_host_amount'])}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF7C3AED),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        Text(
                          payStatus == 'paid'
                              ? 'Paid in full'
                              : 'Due: $balanceKes',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: payStatus == 'paid'
                                ? GinataColors.successSage
                                : GinataColors.warningOchre,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: formStatus == 'completed'
                            ? GinataColors.secondaryContainer.withValues(
                                alpha: 0.7,
                              )
                            : formStatus == 'needs_review'
                            ? GinataColors.warningContainer
                            : GinataColors.surfaceContainerHighOf(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            formStatus == 'completed'
                                ? Icons.check_circle
                                : formStatus == 'needs_review'
                                ? Icons.rule
                                : Icons.pending,
                            size: 12,
                            color: formColor,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              formLabel,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: formColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: GinataColors.outlineOf(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReservationDetailsPage extends StatefulWidget {
  final Map<String, dynamic> reservation;
  final VoidCallback onRefresh;

  const ReservationDetailsPage({
    super.key,
    required this.reservation,
    required this.onRefresh,
  });

  @override
  State<ReservationDetailsPage> createState() => _ReservationDetailsPageState();
}

class _ReservationDetailsPageState extends State<ReservationDetailsPage> {
  late Map<String, dynamic> _reservation;
  Map<String, dynamic>? _timelineData;
  bool _isLoadingTimeline = true;

  @override
  void initState() {
    super.initState();
    _reservation = Map<String, dynamic>.from(widget.reservation);
    _loadTimeline();
  }

  Future<void> _refreshReservation() async {
    final updated = await ApiService.fetchReservation(
      _reservation['id'].toString(),
    );
    if (!mounted || updated == null || updated.isEmpty) return;
    setState(() => _reservation = updated);
  }

  Future<void> _loadTimeline() async {
    final resId = _reservation['id'].toString();
    final timeline = await ApiService.fetchFinancialTimeline(resId);
    if (!mounted) return;
    setState(() {
      _timelineData = timeline;
      _isLoadingTimeline = false;
    });
  }

  void _recordPayment() async {
    final res = _reservation;
    final resId = res['id'].toString();
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
        .trim();

    await showDialog<bool>(
      context: context,
      builder: (_) => PaymentModal(
        reservationId: resId,
        suggestedAmount:
            double.tryParse(res['balance_due']?.toString() ?? '0') ?? 0,
        totalAmount:
            double.tryParse(res['total_amount']?.toString() ?? '0') ?? 0,
        amountPaid: double.tryParse(res['amount_paid']?.toString() ?? '0') ?? 0,
        balanceDue: double.tryParse(res['balance_due']?.toString() ?? '0') ?? 0,
        guestName: guestName.isEmpty ? null : guestName,
      ),
    );
    if (!mounted) return;
    widget.onRefresh();
    await Future.wait([_refreshReservation(), _loadTimeline()]);
  }

  void _shareGuestForm() async {
    final resId = _reservation['id'].toString();
    try {
      final form = await ApiService.generateGuestForm(resId);
      final token = form['token'];
      final link = '${ApiService.baseUrl}/public/forms/$token';

      if (mounted) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Guest Registration Portal Link'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Share this secure post-confirmation check-in link with the guest:',
                ),
                const SizedBox(height: 12),
                SelectableText(
                  link,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Token: $token',
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                Text(
                  'Status: ${form['form_status']}',
                  style: TextStyle(
                    fontSize: 11,
                    color: GinataColors.secondaryOf(context),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _editBooking() async {
    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ManualBookingDialog(initialData: _reservation),
    );
    if (updated == true) {
      widget.onRefresh();
      if (mounted) Navigator.pop(context);
    }
  }

  void _cancelBooking() async {
    final resId = _reservation['id'].toString();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancel Reservation?'),
        content: const Text(
          'Are you sure you want to cancel this booking? This will update the reservation status and audit trail.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Booking'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: GinataColors.alertTerracotta,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await ApiService.cancelReservation(resId, reason: 'Cancelled by host');
        widget.onRefresh();
        if (mounted) Navigator.pop(context);
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error: $e')));
        }
      }
    }
  }

  Future<void> _changeStayStatus({required bool checkIn}) async {
    final reservationId = _reservation['id'].toString();
    try {
      final updated = checkIn
          ? await ApiService.checkIn(reservationId)
          : await ApiService.checkOut(reservationId);
      if (!mounted) return;
      setState(() => _reservation = updated);
      widget.onRefresh();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(checkIn ? 'Guest checked in.' : 'Guest checked out.'),
          backgroundColor: GinataColors.primary,
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update stay status: $error'),
            backgroundColor: GinataColors.alertTerracotta,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = _reservation;
    final guest = res['primary_guest'] ?? {};
    final guestName = '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'
        .trim();
    final prop = res['property'] ?? {};
    final propName = prop['name'] ?? 'Residence';
    final totalKes = GinataFormatters.formatKES(res['total_amount']);
    final paidKes = GinataFormatters.formatKES(res['amount_paid']);
    final balanceKes = GinataFormatters.formatKES(res['balance_due']);
    final reservationStatus = res['reservation_status']?.toString() ?? 'draft';

    final initial = guestName.isNotEmpty ? guestName[0].toUpperCase() : 'G';
    final refLabel =
        (res['booking_reference'] ?? res['id'].toString().substring(0, 8))
            .toString();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: GinataColors.primary,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(left: 4, right: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: Colors.white24,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guestName.isEmpty ? 'Guest' : guestName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '$propName • ${reservationStatus.replaceAll('_', ' ').toUpperCase()} • Ref: $refLabel',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Action Shortcuts Ribbon
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GinataColors.primaryOf(context),
                      foregroundColor: GinataColors.onPrimaryOf(context),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.edit, size: 15),
                    label: const Text(
                      'Edit Booking',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _editBooking,
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 15),
                    label: const Text(
                      'Payment',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _recordPayment,
                  ),
                  if (reservationStatus == 'confirmed' ||
                      reservationStatus == 'checked_in')
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GinataColors.primaryOf(context),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      icon: Icon(
                        reservationStatus == 'confirmed'
                            ? Icons.login
                            : Icons.logout,
                        size: 15,
                      ),
                      label: Text(
                        reservationStatus == 'confirmed'
                            ? 'Check In'
                            : 'Check Out',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () => _changeStayStatus(
                        checkIn: reservationStatus == 'confirmed',
                      ),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: Icon(
                      Icons.receipt_long,
                      size: 15,
                      color: GinataColors.primaryOf(context),
                    ),
                    label: Text(
                      'Invoice',
                      style: TextStyle(
                        fontSize: 12,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(context);
                      final resId = _reservation['id'].toString();
                      try {
                        final inv = await ApiService.createInvoice(resId, {
                          'document_type': 'invoice',
                        });
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              'Invoice ${inv['invoice_number']} ready in Invoice Studio!',
                            ),
                            backgroundColor: GinataColors.primary,
                          ),
                        );
                        navigator.pop();
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(content: Text('Error: $e')),
                        );
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.link, size: 15),
                    label: const Text(
                      'Form Link',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _shareGuestForm,
                  ),
                  if (res['reservation_status'] != 'cancelled')
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GinataColors.alertTerracotta,
                        side: const BorderSide(
                          color: GinataColors.alertTerracotta,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                      icon: const Icon(
                        Icons.cancel_outlined,
                        size: 15,
                        color: GinataColors.alertTerracotta,
                      ),
                      label: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 12,
                          color: GinataColors.alertTerracotta,
                        ),
                      ),
                      onPressed: _cancelBooking,
                    ),
                ],
              ),
              const SizedBox(height: 20),

              // Financial Summary Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(child: _buildFinMetric('TOTAL BILLED', totalKes)),
                    Container(
                      width: 1,
                      height: 32,
                      color: GinataColors.outlineVariantOf(context),
                    ),
                    Expanded(
                      child: _buildFinMetric(
                        'AMOUNT PAID',
                        paidKes,
                        isPositive: true,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 32,
                      color: GinataColors.outlineVariantOf(context),
                    ),
                    Expanded(
                      child: _buildFinMetric(
                        'BALANCE DUE',
                        balanceKes,
                        isWarning:
                            (double.tryParse(res['balance_due'].toString()) ??
                                0) >
                            0,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Unified Financial Timeline
              Text(
                'Unified Financial Timeline',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Booking events, invoice drafts, recorded payments, and issued receipts together.',
                style: TextStyle(
                  fontSize: 11,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 12),

              Expanded(
                child: _isLoadingTimeline
                    ? Center(
                        child: CircularProgressIndicator(
                          color: GinataColors.primaryOf(context),
                        ),
                      )
                    : (_timelineData?['timeline'] as List<dynamic>?)?.isEmpty ??
                          true
                    ? const Center(
                        child: Text('No financial events recorded yet.'),
                      )
                    : ListView.builder(
                        itemCount: (_timelineData!['timeline'] as List<dynamic>)
                            .length,
                        itemBuilder: (ctx, idx) {
                          final item =
                              (_timelineData!['timeline']
                                  as List<dynamic>)[idx];
                          return _buildTimelineRow(
                            item,
                            idx == 0,
                            idx ==
                                (_timelineData!['timeline'] as List<dynamic>)
                                        .length -
                                    1,
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFinMetric(
    String label,
    String value, {
    bool isPositive = false,
    bool isWarning = false,
  }) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: isPositive
                  ? GinataColors.successSage
                  : isWarning
                  ? GinataColors.warningOchre
                  : GinataColors.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineRow(dynamic item, bool isFirst, bool isLast) {
    final type = item['type'] ?? '';
    final title = item['title'] ?? '';
    final desc = item['description'] ?? '';
    final amount = item['amount'];

    IconData icon = Icons.check_circle_outline;
    Color iconColor = GinataColors.primary;

    if (type.contains('payment')) {
      icon = Icons.payments;
      iconColor = GinataColors.secondary;
    } else if (type.contains('receipt')) {
      icon = Icons.verified;
      iconColor = GinataColors.brassGold;
    } else if (type.contains('invoice')) {
      icon = Icons.receipt_long;
      iconColor = GinataColors.primary;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Vertical line and icon
          SizedBox(
            width: 32,
            child: Column(
              children: [
                Icon(icon, size: 18, color: iconColor),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: GinataColors.surfaceContainerHighOf(context),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Event content
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: GinataColors.primaryOf(context),
                        ),
                      ),
                      if (amount != null)
                        Text(
                          GinataFormatters.formatKES(amount),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: type.contains('credit')
                                ? GinataColors.alertTerracotta
                                : GinataColors.primary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: 11,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
