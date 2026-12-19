import '../services/workspace_updates.dart';
import '../services/bookable_homes.dart';
import 'calendar_hold.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import 'manual_booking_dialog.dart';
import 'property_dialogs.dart';
import 'property_utils.dart';
import 'property_wizard_screen.dart';

// ============================================================
// PROPERTY WORKSPACE — GALLERY, CALENDAR, KPI, STAYS & HOST TOOLS
// ============================================================

const List<String> _kMonthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class PropertyWorkspaceScreen extends StatefulWidget {
  final Map<String, dynamic> property;
  final VoidCallback? onNewBooking;

  const PropertyWorkspaceScreen({
    super.key,
    required this.property,
    this.onNewBooking,
  });

  @override
  State<PropertyWorkspaceScreen> createState() =>
      _PropertyWorkspaceScreenState();
}

class _PropertyWorkspaceScreenState extends State<PropertyWorkspaceScreen> with VisibleWorkspaceRead<PropertyWorkspaceScreen> {
  @override
  Future<void> readVisibleData() async {
    if (_loading || _refreshing) return;
    await _load(showSpinner: false);
  }


  late Map<String, dynamic> _property;
  Map<String, dynamic> _calendar = {};
  List<Map<String, dynamic>> _reservations = [];
  List<Map<String, dynamic>> _inventory = [];
  Map<String, dynamic>? _summary;
  bool _loading = true;
  bool _refreshing = false;
  int _galleryPage = 0;
  bool _showAllStays = false;
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    _property = widget.property;
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _load();
  }

  int _loadVersion = 0;
  Future<void> _load({bool showSpinner = false}) async {
    final version = ++_loadVersion;
    bool staysFailed = false;
    final id = propertyText(_property['id']);
    if (id.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    if (showSpinner && mounted) {
      setState(() => _refreshing = true);
    }
    final results = await Future.wait<dynamic>([
      ApiService.fetchProperty(id).catchError((_) => _property),
      ApiService.fetchPropertyCalendar(id).catchError(
            (_) => <String, dynamic>{},
          ),
      ApiService.fetchReservations(propertyId: id).catchError((_) {
        staysFailed = true;
        return <dynamic>[];
      }),
      ApiService.fetchFinancialSummary(propertyId: id).catchError(
            (_) => <String, dynamic>{},
          ),
      ApiService.fetchPropertyInventory(id).catchError(
            (_) => <dynamic>[],
          ),
    ]);
    if (!mounted || version != _loadVersion) return;
    final refreshedProperty = propertyMap(results[0]);
    setState(() {
      if (refreshedProperty.isNotEmpty) _property = refreshedProperty;
      _calendar = propertyMap(results[1]);
      // A failed reservations call must not turn booked nights into vacancies.
      if (staysFailed && _calendar['slots'] is! List) _calendar = {};
      _reservations = staysFailed
          ? [
              for (final slot in propertyMapList(_calendar['slots']))
                {...slot, 'id': slot['reservation_id'],
                 'primary_guest': {'first_name': slot['guest_name']}},
            ]
          : propertyActiveReservations(results[2]);
      final summary = propertyMap(results[3]);
      _summary = summary.isEmpty ? null : summary;
      _inventory = propertyMapList(results[4]);
      _loading = false;
      _refreshing = false;
    });
  }

  String get _propertyId => propertyText(_property['id']);

  List<Map<String, dynamic>> get _externalBlocks =>
      propertyMapList(_calendar['external_blocks']);

  List<String> get _photos => propertyGallery(_property);

  List<Map<String, dynamic>> get _upcomingStays {
    final list = _reservations.where(propertyIsUpcoming).toList();
    list.sort((a, b) {
      final aDate = propertyDate(a['check_in_date']);
      final bDate = propertyDate(b['check_in_date']);
      return (aDate ?? DateTime(2100)).compareTo(bDate ?? DateTime(2100));
    });
    return list;
  }

  List<Map<String, dynamic>> _staysOn(DateTime day) {
    return _reservations
        .where((reservation) => propertyCoversDay(reservation, day))
        .toList();
  }

  List<Map<String, dynamic>> _blocksOn(DateTime day) {
    return _externalBlocks.where((block) => propertyCoversDay(block, day)).toList();
  }

  double get _occupancy30 {
    final today = propertyDay(DateTime.now());
    var booked = 0;
    for (var index = 0; index < 30; index++) {
      if (_staysOn(today.add(Duration(days: index))).isNotEmpty) booked++;
    }
    return booked / 30 * 100;
  }

  Future<void> _openWizard() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PropertyWizardScreen(property: _property),
      ),
    );
    if (saved == true && mounted) _load(showSpinner: true);
  }

  Future<void> _bookStay({DateTime? checkIn, DateTime? checkOut}) async {
    if (bookableHomes([_property]).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Activate this home and its units before booking.')),
      );
      return;
    }
    final start = checkIn ?? propertyDay(DateTime.now()).add(const Duration(days: 3));
    final end = checkOut ?? start.add(const Duration(days: 2));
    await showDialog(
      context: context,
      builder: (_) => ManualBookingDialog(
        initialData: {
          'property_id': _property['id'],
          'check_in_date': propertyIsoDate(start),
          'check_out_date': propertyIsoDate(end),
        },
      ),
    );
    if (mounted) _load(showSpinner: true);
  }

  Future<void> _openInventory() async {
    await showDialog(
      context: context,
      builder: (_) => PropertyInventoryDialog(property: _property),
    );
    if (mounted) _load(showSpinner: true);
  }

  Future<void> _openSync() async {
    await showDialog(
      context: context,
      builder: (_) => PropertySyncDialog(
        property: _property,
        onUpdated: () => _load(showSpinner: true),
      ),
    );
    if (mounted) _load(showSpinner: true);
  }

  Future<void> _openAvailability() async {
    await showDialog(
      context: context,
      builder: (_) => PropertyAvailabilityDialog(property: _property),
    );
  }

  Future<void> _openPerformance() async {
    await showDialog(
      context: context,
      builder: (_) => PropertyPerformanceDialog(property: _property),
    );
  }

  Future<void> _openExpenses() async {
    await showDialog(
      context: context,
      builder: (_) => PropertyExpensesDialog(property: _property),
    );
    if (mounted) _load(showSpinner: true);
  }

  Future<void> _shareListing() => showPropertyShare(context, _property);

  Future<void> _copyFeed() async {
    await Clipboard.setData(
      ClipboardData(text: ApiService.propertyFeedUrl(_property)),
    );
    _showMessage('iCal export link copied.', GinataColors.primary);
  }

  Future<void> _deleteProperty() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete property?'),
        content: Text(
          'Delete "${_property['name']}"? This removes the home from your '
          'portfolio and cannot be undone.',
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
      await ApiService.deleteProperty(_propertyId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      _showMessage(
        'Could not delete: $error',
        GinataColors.alertTerracotta,
      );
    }
  }

  void _showMessage(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: color),
    );
  }

  void _openGallery(int index) {
    if (_photos.isEmpty) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (_) => _GalleryViewer(
        images: _photos,
        initialIndex: index.clamp(0, _photos.length - 1),
        title: propertyText(_property['name']),
      ),
    );
  }

  void _openStay(Map<String, dynamic> reservation) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: GinataColors.secondaryContainer,
              child: Text(
                propertyGuestName(reservation).substring(0, 1).toUpperCase(),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: GinataColors.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    propertyGuestName(reservation),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    propertySourceLabel(reservation['booking_source']),
                    style: TextStyle(
                      fontSize: 11,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(
              Icons.date_range_outlined,
              '${GinataFormatters.formatDate(propertyDate(reservation['check_in_date']))}'
              ' → ${GinataFormatters.formatDate(propertyDate(reservation['check_out_date']))}',
            ),
            _detailRow(
              Icons.nights_stay_outlined,
              '${reservation['number_of_nights'] ?? '—'} nights · '
              '${reservation['number_of_guests'] ?? '—'} guests',
            ),
            _detailRow(
              Icons.payments_outlined,
              '${GinataFormatters.formatKES(reservation['total_amount'])} total · '
              '${GinataFormatters.formatKES(reservation['balance_due'])} balance',
            ),
            _detailRow(
              Icons.verified_outlined,
              'Payment: ${propertyText(reservation['payment_status']).ifEmpty('pending')} · '
              '${propertyText(reservation['reservation_status']).ifEmpty('confirmed')}',
            ),
            if (propertyText(reservation['special_requests']).trim().isNotEmpty)
              _detailRow(
                Icons.chat_bubble_outline,
                propertyText(reservation['special_requests']),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _editStay(reservation);
            },
            icon: const Icon(Icons.edit_calendar_outlined, size: 17),
            label: const Text('Manage stay'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: GinataColors.secondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editStay(Map<String, dynamic> reservation) async {
    await showDialog(
      context: context,
      builder: (_) => ManualBookingDialog(initialData: reservation),
    );
    if (mounted) _load(showSpinner: true);
  }

  void _openDay(DateTime day) {
    final stays = _staysOn(day);
    final blocks = _blocksOn(day);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GinataColors.surfaceOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final bottom = MediaQuery.viewPaddingOf(ctx).bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: GinataColors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${day.day} ${_kMonthNames[day.month - 1]} ${day.year}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: GinataColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stays.isEmpty && blocks.isEmpty
                    ? 'Available for a direct booking.'
                    : '${stays.length} stay${stays.length == 1 ? '' : 's'} · '
                        '${blocks.length} block${blocks.length == 1 ? '' : 's'}',
                style: TextStyle(
                  fontSize: 12,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 14),
              if (stays.isEmpty && blocks.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: GinataColors.successContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.event_available,
                        size: 18,
                        color: GinataColors.successSage,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'This night is free. Start a booking and keep the '
                          'calendar in sync.',
                          style: TextStyle(fontSize: 12, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              for (final stay in stays)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: GinataColors.secondaryContainer,
                    child: Text(
                      propertyGuestName(stay).substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: GinataColors.onSecondaryContainer,
                      ),
                    ),
                  ),
                  title: Text(
                    propertyGuestName(stay),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    '${propertySourceLabel(stay['booking_source'])} · '
                    '${propertyText(stay['reservation_status']).replaceAll('_', ' ')}',
                    style: const TextStyle(fontSize: 11),
                  ),
                  trailing: Text(
                    GinataFormatters.formatKES(stay['total_amount']),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openStay(stay);
                  },
                ),
              for (final block in blocks)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: GinataColors.warningContainer,
                    child: Icon(
                      Icons.sync_lock_outlined,
                      size: 18,
                      color: GinataColors.warningOchre,
                    ),
                  ),
                  title: Text(
                    block['source'] == 'manual' ? 'Blocked by host' : '${propertySourceLabel(block['source'])} block',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  trailing: block['source'] == 'manual' ? TextButton(
                    onPressed: () { Navigator.pop(ctx); _manageBlock(day, block); },
                    child: const Text('Unblock'),
                  ) : null,
                  subtitle: Text(
                    propertyText(block['summary']).ifEmpty('External calendar hold'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              if (stays.isEmpty && blocks.isEmpty && !day.isBefore(propertyDay(DateTime.now())))
                TextButton.icon(onPressed: () { Navigator.pop(ctx); _manageBlock(day); },
                  icon: const Icon(Icons.event_busy_outlined), label: const Text('Block dates')),
              const SizedBox(height: 8),
              if (blocks.isEmpty)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: GinataColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _bookStay(
                      checkIn: day,
                      checkOut: day.add(const Duration(days: 1)),
                    );
                  },
                  icon: const Icon(Icons.add_task, size: 18),
                  label: Text(
                    stays.isEmpty ? 'Book this night' : 'Add another booking',
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final side = width > 1200 ? (width - 1120) / 2 : (width < 640 ? 14.0 : 24.0);
    final status = propertyText(_property['status']).ifEmpty('active');
    final statusColor = propertyStatusColor(status);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              propertyText(_property['name']).ifEmpty('Property'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            Text(
              'Property workspace',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: GinataColors.textMutedOf(context),
              ),
            ),
          ],
        ),
        actions: [
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
          IconButton(
            tooltip: 'Edit property',
            onPressed: _openWizard,
            icon: Icon(Icons.edit_outlined, color: GinataColors.primaryOf(context)),
          ),
          PopupMenuButton<String>(
            tooltip: 'Property actions',
            onSelected: (value) {
              if (value == 'share') _shareListing();
              if (value == 'delete') _deleteProperty();
              if (value == 'gallery') _openGallery(0);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'gallery',
                child: Text('View gallery'),
              ),
              PopupMenuItem(
                value: 'share',
                child: Text('Share listing'),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  'Delete property',
                  style: TextStyle(color: GinataColors.alertTerracotta),
                ),
              ),
            ],
          ),
          SizedBox(width: side > 24 ? side - 16 : 4),
        ],
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : RefreshIndicator(
              onRefresh: () => _load(showSpinner: false),
              color: GinataColors.primary,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(side, 4, side, 40),
                children: [
                  _buildGalleryHero(context, status, statusColor),
                  const SizedBox(height: 16),
                  _buildTitleBlock(context, status, statusColor),
                  const SizedBox(height: 14),
                  _buildActions(context),
                  const SizedBox(height: 18),
                  _buildKpis(context),
                  const SizedBox(height: 18),
                  _buildCalendarAndStays(context),
                  const SizedBox(height: 18),
                  _buildAmenitiesAndRules(context),
                  const SizedBox(height: 18),
                  _buildInventoryCard(context),
                  const SizedBox(height: 18),
                  _buildChannelCard(context),
                  const SizedBox(height: 18),
                  _buildDangerZone(context),
                ],
              ),
            ),
    );
  }

  Widget _buildGalleryHero(
    BuildContext context,
    String status,
    Color statusColor,
  ) {
    final photos = _photos;
    final height = MediaQuery.sizeOf(context).width < 700 ? 220.0 : 330.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photos.isEmpty)
              Container(
                decoration: const BoxDecoration(
                  gradient: GinataColors.portfolioGradient,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 46,
                        color: GinataColors.primary.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Add photos from Edit property',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: GinataColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              PageView.builder(
                itemCount: photos.length,
                onPageChanged: (value) => setState(() => _galleryPage = value),
                itemBuilder: (context, index) => GestureDetector(
                  onTap: () => _openGallery(index),
                  child: Image.network(
                    photos[index],
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: GinataColors.surfaceContainerOf(context),
                      child: const Center(
                        child: Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.24),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.3),
                    ],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              top: 14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      kPropertyStatusLabels[status] ?? status,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (photos.isNotEmpty)
              Positioned(
                right: 14,
                bottom: 14,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    onTap: () => _openGallery(_galleryPage),
                    borderRadius: BorderRadius.circular(9),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.fullscreen,
                            size: 16,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${_galleryPage + 1} / ${photos.length}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (photos.length > 1)
              Positioned(
                left: 14,
                right: 14,
                bottom: 15,
                child: Row(
                  children: [
                    for (var index = 0; index < photos.length; index++)
                      Expanded(
                        child: Container(
                          height: 3,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: index == _galleryPage
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTitleBlock(
    BuildContext context,
    String status,
    Color statusColor,
  ) {
    final units = _property['units'] is List
        ? (_property['units'] as List).length
        : 0;
    return Column(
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
                    propertyText(_property['name']).ifEmpty('Untitled home'),
                    style: TextStyle(
                      fontSize: 20,
                      height: 1.15,
                      fontWeight: FontWeight.w900,
                      color: GinataColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.place_outlined,
                        size: 14,
                        color: GinataColors.textMutedOf(context),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          propertyLocation(_property),
                          style: TextStyle(
                            fontSize: 12,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: GinataColors.surfaceContainerLowOf(context),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: GinataColors.outlineVariantOf(context)),
              ),
              child: Text(
                kPropertyTypeLabels[propertyText(_property['property_type'])] ??
                    'Home',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: GinataColors.secondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            _InfoPill(
              icon: Icons.bed_outlined,
              label: propertyCount(_property['bedrooms'], 'bedroom'),
            ),
            _InfoPill(
              icon: Icons.bathtub_outlined,
              label: propertyCount(_property['bathrooms'], 'bathroom'),
            ),
            _InfoPill(
              icon: Icons.people_outline,
              label: propertyCount(_property['max_guests'], 'guest'),
            ),
            if (units > 0)
              _InfoPill(
                icon: Icons.meeting_room_outlined,
                label: '$units ${units == 1 ? 'unit' : 'units'}',
              ),
            _InfoPill(
              icon: Icons.payments_outlined,
              label:
                  '${GinataFormatters.formatKES(_property['default_nightly_rate'])} / night',
            ),
          ],
        ),
        if (propertyText(_property['description']).trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            propertyText(_property['description']).trim(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActions(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (bookableHomes([_property]).isNotEmpty)
          _QuickAction(
            icon: Icons.add_task,
            label: 'Book stay',
            color: GinataColors.primary,
            onTap: () => _bookStay(),
          ),
        _QuickAction(
          icon: Icons.edit_outlined,
          label: 'Edit home',
          color: GinataColors.secondary,
          onTap: _openWizard,
        ),
        _QuickAction(
          icon: Icons.inventory_2_outlined,
          label: 'Inventory',
          color: GinataColors.brassGold,
          onTap: _openInventory,
        ),
        _QuickAction(
          icon: Icons.sync,
          label: 'iCal sync',
          color: GinataColors.successSage,
          onTap: _openSync,
        ),
        _QuickAction(
          icon: Icons.calendar_month_outlined,
          label: 'Availability',
          color: GinataColors.secondary,
          onTap: _openAvailability,
        ),
        _QuickAction(
          icon: Icons.insights_outlined,
          label: 'Performance',
          color: GinataColors.primary,
          onTap: _openPerformance,
        ),
        _QuickAction(
          icon: Icons.payments_outlined,
          label: 'Expenses',
          color: GinataColors.warningOchre,
          onTap: _openExpenses,
        ),
        _QuickAction(
          icon: Icons.ios_share,
          label: 'Share',
          color: GinataColors.secondary,
          onTap: _shareListing,
        ),
      ],
    );
  }

  Widget _buildKpis(BuildContext context) {
    final summary = _summary ?? const <String, dynamic>{};
    final tiles = [
      _KpiData(
        icon: Icons.percent_rounded,
        label: 'Occupancy · 30d',
        value: '${_occupancy30.toStringAsFixed(0)}%',
        color: GinataColors.secondary,
        caption: 'Based on confirmed stays',
      ),
      _KpiData(
        icon: Icons.account_balance_wallet_outlined,
        label: 'Collected',
        value: GinataFormatters.formatKES(summary['collected_revenue']),
        color: GinataColors.successSage,
        caption: 'Verified payments',
      ),
      _KpiData(
        icon: Icons.pending_actions_outlined,
        label: 'Pending balance',
        value: GinataFormatters.formatKES(summary['pending_balance']),
        color: GinataColors.warningOchre,
        caption: 'Due from guests',
      ),
      _KpiData(
        icon: Icons.trending_up,
        label: 'Net operating profit',
        value: GinataFormatters.formatKES(summary['net_operating_profit']),
        color: GinataColors.primary,
        caption: 'After expenses',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final minWidth = 154 * scale.clamp(1.0, 2.0);
        final columns =
            constraints.maxWidth >= 860 &&
                constraints.maxWidth >= 4 * minWidth + 30
            ? 4
            : constraints.maxWidth >= 2 * minWidth + 10
            ? 2
            : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final tile in tiles)
              SizedBox(
                width: width,
                child: _KpiTile(data: tile),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCalendarAndStays(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final calendar = _buildCalendarCard(context);
        final stays = _buildStaysCard(context);
        if (constraints.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: calendar),
              const SizedBox(width: 14),
              Expanded(flex: 2, child: stays),
            ],
          );
        }
        return Column(
          children: [
            calendar,
            const SizedBox(height: 14),
            stays,
          ],
        );
      },
    );
  }

  Future<void> _manageBlock(DateTime day, [Map? block]) async {
    if (await manageHold(context, [_property], day, block: block,
      onSaved: (first, _) { if(mounted && block == null) _month = DateTime(first.year, first.month); },
      onUncertain: () => _load(showSpinner: true),
    ) && mounted) {
      await _load(showSpinner: true);
    }
  }

  Widget _buildCalendarCard(BuildContext context) {
    if (!_calendar.containsKey('external_blocks')) {
      return TextButton(onPressed: () => _load(showSpinner: true),
          child: Text('Availability unavailable. Tap to retry.'));
    }
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 480;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final leading = DateTime(_month.year, _month.month, 1).weekday - 1;
    final today = propertyDay(DateTime.now());
    final nowMonth = DateTime(today.year, today.month, 1);
    final cells = <Widget>[];
    for (var index = 0; index < leading; index++) {
      cells.add(const SizedBox.shrink());
    }
    for (var dayNumber = 1; dayNumber <= daysInMonth; dayNumber++) {
      final day = DateTime(_month.year, _month.month, dayNumber);
      final stays = _staysOn(day);
      final blocks = _blocksOn(day);
      final isBooked = stays.isNotEmpty;
      final isBlocked = !isBooked && blocks.isNotEmpty;
      final isPast = day.isBefore(today);
      final isToday = day == today;
      cells.add(
        _CalendarDay(
          day: day,
          compact: compact,
          isBooked: isBooked,
          isBlocked: isBlocked,
          isPast: isPast,
          isToday: isToday,
          guest: isBooked ? propertyGuestName(stays.first) : null,
          onTap: () => _openDay(day),
        ),
      );
    }
    final remainder = cells.length % 7;
    if (remainder != 0) {
      for (var index = 0; index < 7 - remainder; index++) {
        cells.add(const SizedBox.shrink());
      }
    }

    return _WorkspaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_outlined,
                size: 18,
                color: GinataColors.secondary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${_kMonthNames[_month.month - 1]} ${_month.year}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Block dates',
                icon: const Icon(Icons.event_busy_outlined),
                onPressed: () => _manageBlock(_month),
              ),
              IconButton(
                tooltip: 'Previous month',
                visualDensity: VisualDensity.compact,
                onPressed: _month.isAfter(nowMonth)
                    ? () => setState(() => _month = DateTime(_month.year, _month.month - 1, 1))
                    : null,
                icon: const Icon(Icons.chevron_left, size: 20),
              ),
              IconButton(
                tooltip: 'Next month',
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1, 1)),
                icon: const Icon(Icons.chevron_right, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final label in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: GinataColors.textMutedOf(context),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: compact ? 1.0 : 1.15,
            children: cells,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: const [
              _LegendDot(color: GinataColors.primary, label: 'Booked'),
              _LegendDot(color: GinataColors.warningOchre, label: 'Blocked'),
              _LegendDot(color: GinataColors.surfaceContainerHigh, label: 'Available'),
              _LegendDot(color: GinataColors.brassGold, label: 'Today'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStaysCard(BuildContext context) {
    final all = _upcomingStays;
    final visible = _showAllStays ? all : all.take(5).toList();
    return _WorkspaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.luggage_outlined,
                size: 18,
                color: GinataColors.secondary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Upcoming stays',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: GinataColors.secondaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${all.length}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: GinataColors.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (all.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    size: 32,
                    color: GinataColors.successSage.withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'No upcoming stays',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: GinataColors.textPrimaryOf(context),
                    ),
                  ),
                  Text(
                    'No upcoming stays. Check the calendar for blocked dates.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      color: GinataColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final stay in visible) ...[
              _StayRow(
                stay: stay,
                onTap: () => _openStay(stay),
                onManage: () => _editStay(stay),
              ),
              if (stay != visible.last) const Divider(height: 16),
            ],
          if (all.length > 5)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _showAllStays = !_showAllStays),
                child: Text(
                  _showAllStays
                      ? 'Show fewer'
                      : 'Show all ${all.length} stays',
                ),
              ),
            ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _bookStay(),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Add a booking'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmenitiesAndRules(BuildContext context) {
    final amenities = (_property['amenities'] is List
            ? _property['amenities'] as List
            : const [])
        .map(propertyText)
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    final rules = propertyText(_property['house_rules']).trim();
    return LayoutBuilder(
      builder: (context, constraints) {
        final amenitiesCard = _WorkspaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle(
                icon: Icons.auto_awesome_outlined,
                title: 'Amenities',
              ),
              const SizedBox(height: 10),
              if (amenities.isEmpty)
                Text(
                  'No amenities added yet. Edit the home to showcase what '
                  'makes it special.',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final amenity in amenities)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: GinataColors.surfaceContainerLowOf(context),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: GinataColors.outlineVariantOf(context),
                          ),
                        ),
                        child: Text(
                          amenity,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: _openWizard,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit amenities'),
              ),
            ],
          ),
        );
        final rulesCard = _WorkspaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SectionTitle(
                icon: Icons.rule_outlined,
                title: 'House rules',
              ),
              const SizedBox(height: 10),
              Text(
                rules.isEmpty
                    ? 'No house rules set. Add check-in times, smoking and '
                        'pet policies so guests know what to expect.'
                    : rules,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.55,
                  color: GinataColors.textSecondaryOf(context),
                ),
              ),
              if (rules.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _openWizard,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit rules'),
                  ),
                ),
            ],
          ),
        );
        if (constraints.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: amenitiesCard),
              const SizedBox(width: 14),
              Expanded(child: rulesCard),
            ],
          );
        }
        return Column(
          children: [
            amenitiesCard,
            const SizedBox(height: 14),
            rulesCard,
          ],
        );
      },
    );
  }

  Widget _buildInventoryCard(BuildContext context) {
    final items = _inventory.take(5).toList();
    return _WorkspaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _SectionTitle(
                icon: Icons.inventory_2_outlined,
                title: 'Inventory',
              ),
              const Spacer(),
              TextButton(
                onPressed: _openInventory,
                child: const Text('Manage'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (_inventory.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: GinataColors.surfaceContainerLowOf(context),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 22,
                    color: GinataColors.brassGold.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Track furniture, linen and appliances so replacement '
                      'costs never surprise you.',
                      style: TextStyle(fontSize: 11, height: 1.4),
                    ),
                  ),
                  TextButton(
                    onPressed: _openInventory,
                    child: const Text('Add items'),
                  ),
                ],
              ),
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: GinataColors.surfaceContainerLowOf(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.chair_outlined,
                        size: 16,
                        color: GinataColors.secondary,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            propertyText(item['name']).ifEmpty('Item'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            [
                              propertyText(item['category']),
                              if (propertyText(item['room']).trim().isNotEmpty)
                                propertyText(item['room']),
                            ].where((value) => value.trim().isNotEmpty).join(' · '),
                            style: TextStyle(
                              fontSize: 10,
                              color: GinataColors.textMutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '×${item['quantity'] ?? 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: GinataColors.secondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: propertyText(item['condition']) == 'Excellent'
                            ? GinataColors.successContainer.withValues(alpha: 0.6)
                            : GinataColors.surfaceContainerOf(context),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        propertyText(item['condition']).ifEmpty('Good'),
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          if (_inventory.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '+${_inventory.length - 5} more items tracked',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: GinataColors.textMutedOf(context),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChannelCard(BuildContext context) {
    final airbnb = propertyText(_property['airbnb_ical_url']).trim();
    final booking = propertyText(_property['booking_com_ical_url']).trim();
    final lastSynced = propertyDate(_property['last_synced_at']);
    return _WorkspaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _SectionTitle(
                icon: Icons.sync_alt,
                title: 'Channel calendar sync',
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _openSync,
                icon: const Icon(Icons.settings_outlined, size: 15),
                label: const Text('Configure'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            lastSynced == null
                ? 'Not synced yet. Connect Airbnb and Booking.com iCal feeds '
                    'to keep availability accurate.'
                : 'Last synced ${GinataFormatters.formatDate(lastSynced)}. '
                    'External holds appear on the calendar as channel blocks.',
            style: TextStyle(
              fontSize: 11,
              height: 1.45,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ChannelPill(
                label: 'Airbnb',
                connected: airbnb.isNotEmpty,
              ),
              _ChannelPill(
                label: 'Booking.com',
                connected: booking.isNotEmpty,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: GinataColors.surfaceContainerLowOf(context),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: GinataColors.outlineVariantOf(context),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.link,
                      size: 14,
                      color: GinataColors.secondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Personal iCal export link',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy export link',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.copy, size: 15),
                      onPressed: _copyFeed,
                    ),
                  ],
                ),
                Text(
                  ApiService.propertyFeedUrl(_property),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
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

  Widget _buildDangerZone(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GinataColors.errorContainer.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: GinataColors.alertTerracotta.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.shield_outlined,
            size: 20,
            color: GinataColors.alertTerracotta.withValues(alpha: 0.85),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remove this property',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: GinataColors.textPrimaryOf(context),
                  ),
                ),
                Text(
                  'Deleting a home cannot be undone.',
                  style: TextStyle(fontSize: 10, color: GinataColors.textMutedOf(context)),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _deleteProperty,
            style: TextButton.styleFrom(
              foregroundColor: GinataColors.alertTerracotta,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// WIDGET CLASS DEFINITIONS (after the build method)
// ============================================================

class _GalleryViewer extends StatelessWidget {
  final List<String> images;
  final int initialIndex;
  final String title;

  const _GalleryViewer({
    required this.images,
    required this.initialIndex,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    final pageController = PageController(initialPage: initialIndex);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: GinataColors.textPrimaryOf(context),
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.close, color: GinataColors.textSecondaryOf(context)),
            tooltip: 'Close gallery',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: pageController,
            itemCount: images.length,
            itemBuilder: (context, index) {
              return GestureDetector(
                onTap: () => Navigator.pop(context),
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Image.network(
                    images[index],
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: GinataColors.textMutedOf(context),
                        size: 32,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (images.length > 1)
            Positioned(
              bottom: 40,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < images.length; i++)
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == initialIndex
                            ? GinataColors.primary
                            : GinataColors.primary.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(4),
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

class _WorkspaceCard extends StatelessWidget {
  final Widget child;

  const _WorkspaceCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: GinataColors.outlineVariantOf(context),
        ),
        boxShadow: const [GinataDesign.shadowSm],
      ),
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: GinataColors.secondary),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: GinataColors.textPrimaryOf(context),
          ),
        ),
      ],
    );
  }
}

class _KpiData {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final String caption;

  _KpiData({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.caption,
  });
}

class _KpiTile extends StatelessWidget {
  final _KpiData data;

  const _KpiTile({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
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
              Icon(data.icon, size: 17, color: data.color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  data.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.textMutedOf(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            data.value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: data.color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            data.caption,
            style: TextStyle(
              fontSize: 11,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  final DateTime day;
  final bool compact;
  final bool isBooked;
  final bool isBlocked;
  final bool isPast;
  final bool isToday;
  final String? guest;
  final VoidCallback onTap;

  const _CalendarDay({
    required this.day,
    required this.compact,
    required this.isBooked,
    required this.isBlocked,
    required this.isPast,
    required this.isToday,
    this.guest,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bookedColor = GinataColors.primary.withValues(alpha: 0.88);
    final blockedColor = GinataColors.warningOchre.withValues(alpha: 0.88);
    final availableColor = GinataColors.surfaceContainerHighOf(context);
    final pastColor = GinataColors.surfaceContainerOf(context).withValues(alpha: 0.5);
    final todayBorder = GinataColors.brassGold;
    final todayText = Colors.white;

    Color getCellColor() {
      if (isToday) return todayBorder;
      if (isPast) return pastColor;
      if (isBooked) return bookedColor;
      if (isBlocked) return blockedColor;
      return availableColor;
    }

    Color getTextColor() {
      if (isToday) return todayText;
      if (isPast) return GinataColors.textMutedOf(context);
      if (isBooked || isBlocked) return Colors.white;
      return GinataColors.textPrimaryOf(context);
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
        decoration: BoxDecoration(
          color: getCellColor(),
          borderRadius: BorderRadius.circular(6),
          border: isToday
              ? Border.all(color: todayBorder, width: 1.5)
              : null,
        ),
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontSize: compact ? 10 : 11,
            fontWeight: FontWeight.bold,
            color: getTextColor(),
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: GinataColors.textPrimaryOf(context),
          ),
        ),
      ],
    );
  }
}

class _StayRow extends StatelessWidget {
  final Map<String, dynamic> stay;
  final VoidCallback onTap;
  final VoidCallback onManage;

  const _StayRow({
    required this.stay,
    required this.onTap,
    required this.onManage,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: GinataColors.secondaryContainer,
          child: Text(
            propertyGuestName(stay).substring(0, 1).toUpperCase(),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: GinataColors.onSecondaryContainer,
            ),
          ),
        ),
        title: Text(
          propertyGuestName(stay),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          '${propertySourceLabel(stay['booking_source'])} · '
          '${propertyText(stay['reservation_status']).replaceAll('_', ' ')}',
          style: const TextStyle(fontSize: 11),
        ),
        trailing: Text(
          GinataFormatters.formatKES(stay['total_amount']),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        onTap: onTap,
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: GinataColors.surfaceContainerLowOf(context),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: GinataColors.secondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: 0.28),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChannelPill extends StatelessWidget {
  final String label;
  final bool connected;

  const _ChannelPill({required this.label, required this.connected});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: connected
            ? GinataColors.secondaryContainer.withValues(alpha: 0.72)
            : GinataColors.surfaceContainerLowOf(context),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: connected
              ? GinataColors.secondary.withValues(alpha: 0.35)
              : GinataColors.outlineVariantOf(context),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            connected
                ? Icons.wifi
                : Icons.wifi_off,
            size: 12,
            color: connected
                ? GinataColors.successSage
                : GinataColors.textMutedOf(context),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: connected
                  ? GinataColors.secondaryOf(context)
                  : GinataColors.textMutedOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// PROPERTIES — PORTFOLIO, INTERACTIVE CARDS & WORKSPACE
// ============================================================
