import 'share_homes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
import '../theme/ginata_ui.dart';
import 'manual_booking_dialog.dart';
import 'property_dialogs.dart';
import 'property_wizard_screen.dart';
import 'property_workspace_screen.dart';
import 'property_utils.dart';
class PropertiesScreen extends StatefulWidget {
  final int refreshVersion;
  final VoidCallback? onNewBooking;

  const PropertiesScreen({super.key, this.onNewBooking, this.refreshVersion = 0});

  @override
  State<PropertiesScreen> createState() => _PropertiesScreenState();
}

class _PropertiesScreenState extends State<PropertiesScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _properties = [];
  List<Map<String, dynamic>> _reservations = [];
  List<Map<String, dynamic>> _blocks = [];
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String _statusFilter = 'all';
  String _typeFilter = 'all';
  String _sortBy = 'newest';
  String _viewMode = 'grid';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant PropertiesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = _properties.isEmpty;
        _error = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        ApiService.fetchProperties(),
        ApiService.fetchReservations(),
        ApiService.fetchExternalBlocks(),
      ]);
      if (!mounted) return;
      setState(() {
        _properties = propertyMapList(results[0]);
        _reservations = propertyActiveReservations(results[1]);
        _blocks = propertyMapList(results[2]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your portfolio. Check your connection and '
            'try again.';
        _loading = false;
      });
    }
  }

  Map<String, List<Map<String, dynamic>>> _groupReservations() {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final reservation in _reservations) {
      final id = propertyText(reservation['property_id']);
      if (id.isEmpty) continue;
      grouped.putIfAbsent(id, () => []).add(reservation);
    }
    return grouped;
  }

  bool _propertyBookedOn(
    String propertyId,
    DateTime day,
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    return (grouped[propertyId] ?? const [])
        .any((reservation) => propertyCoversDay(reservation, day));
  }

  int _bookedNights(
    String propertyId,
    DateTime start,
    int days,
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    var count = 0;
    for (var index = 0; index < days; index++) {
      if (_propertyBookedOn(propertyId, start.add(Duration(days: index)), grouped)) {
        count++;
      }
    }
    return count;
  }

  int get _upcomingStays {
    final today = propertyDay(DateTime.now());
    final limit = today.add(const Duration(days: 30));
    return _reservations.where((reservation) {
      final checkIn = propertyDate(reservation['check_in_date']);
      return checkIn != null &&
          !checkIn.isBefore(today) &&
          checkIn.isBefore(limit);
    }).length;
  }

  double _portfolioOccupancy(
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    final active = _properties.where((property) {
      final status = propertyText(property['status']).ifEmpty('active');
      return status == 'active';
    }).toList();
    if (active.isEmpty) return 0;
    final today = propertyDay(DateTime.now());
    var booked = 0;
    for (final property in active) {
      booked += _bookedNights(
        propertyText(property['id']),
        today,
        30,
        grouped,
      );
    }
    return booked / (active.length * 30) * 100;
  }

  List<Map<String, dynamic>> get _filteredProperties {
    final query = _searchQuery.trim().toLowerCase();
    final list = _properties.where((property) {
      final status =
          propertyText(property['status']).ifEmpty('active').toLowerCase();
      final type =
          propertyText(property['property_type']).ifEmpty('villa').toLowerCase();
      if (_statusFilter != 'all' && status != _statusFilter) return false;
      if (_typeFilter != 'all' && type != _typeFilter) return false;
      if (query.isEmpty) return true;
      final haystack = [
        property['name'],
        property['city'],
        property['country'],
        property['address'],
        property['description'],
        (property['amenities'] is List
            ? (property['amenities'] as List).join(' ')
            : ''),
      ].map(propertyText).join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();

    double rate(Map<String, dynamic> property) =>
        double.tryParse(propertyText(property['default_nightly_rate'])) ?? 0;
    switch (_sortBy) {
      case 'name':
        list.sort((a, b) => propertyText(a['name'])
            .toLowerCase()
            .compareTo(propertyText(b['name']).toLowerCase()));
      case 'price_low':
        list.sort((a, b) => rate(a).compareTo(rate(b)));
      case 'price_high':
        list.sort((a, b) => rate(b).compareTo(rate(a)));
      case 'oldest':
        list.sort((a, b) => propertyText(a['created_at'])
            .compareTo(propertyText(b['created_at'])));
      default:
        list.sort((a, b) => propertyText(b['created_at'])
            .compareTo(propertyText(a['created_at'])));
    }
    return list;
  }

  Future<void> _openWorkspace(Map<String, dynamic> property) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PropertyWorkspaceScreen(
          property: property,
          onNewBooking: widget.onNewBooking,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openWizard({Map<String, dynamic>? property}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PropertyWizardScreen(property: property),
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _bookProperty(Map<String, dynamic> property) async {
    await showDialog(
      context: context,
      builder: (_) => ManualBookingDialog(
        initialData: {
          'property_id': property['id'],
        },
      ),
    );
    if (mounted) _load();
  }

  Future<void> _handleAction(
    String action,
    Map<String, dynamic> property,
  ) async {
    switch (action) {
      case 'open':
        await _openWorkspace(property);
      case 'edit':
        await _openWizard(property: property);
      case 'book':
        await _bookProperty(property);
      case 'inventory':
        await showDialog(
          context: context,
          builder: (_) => PropertyInventoryDialog(property: property),
        );
      case 'sync':
        await showDialog(
          context: context,
          builder: (_) => PropertySyncDialog(
            property: property,
            onUpdated: _load,
          ),
        );
      case 'availability':
        await showDialog(
          context: context,
          builder: (_) => PropertyAvailabilityDialog(property: property),
        );
      case 'performance':
        await showDialog(
          context: context,
          builder: (_) => PropertyPerformanceDialog(property: property),
        );
      case 'expenses':
        await showDialog(
          context: context,
          builder: (_) => PropertyExpensesDialog(property: property),
        );
      case 'duplicate':
        await _duplicate(property);
      case 'share':
        _share(property);
      case 'report':
        await _copyReport(property);
      case 'delete':
        await _delete(property);
    }
  }

  Future<void> _duplicate(Map<String, dynamic> property) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Duplicate this home?'),
        content: Text(
          'Create a copy of "${property['name']}" with the same rates, fees, '
          'cover photo, gallery and calendar feeds. Bookings are not copied.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Duplicate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final baseName = '${propertyText(property['name']).ifEmpty('Home')} (Copy)';
    final slugBase = baseName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    try {
      await ApiService.createProperty({
        'name': baseName,
        'slug': '$slugBase-${DateTime.now().millisecondsSinceEpoch}',
        'address': property['address'],
        'city': property['city'],
        'country': propertyText(property['country']).ifEmpty('Kenya'),
        'property_type': propertyText(property['property_type']).ifEmpty('villa'),
        'status': 'inactive',
        'default_nightly_rate': property['default_nightly_rate'],
        'currency': propertyText(property['currency']).ifEmpty('KES'),
        'cleaning_fee': property['cleaning_fee'],
        'tax_rate': 0,
        'image_url': property['image_url'],
        'description': property['description'],
        'house_rules': property['house_rules'],
        'amenities': property['amenities'] ?? [],
        'gallery_urls': property['gallery_urls'] ?? [],
        'bedrooms': property['bedrooms'],
        'bathrooms': property['bathrooms'],
        'max_guests': property['max_guests'],
        'airbnb_ical_url': property['airbnb_ical_url'],
        'booking_com_ical_url': property['booking_com_ical_url'],
      });
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"$baseName" created as inactive. Review it, then go live.'),
          backgroundColor: GinataColors.successSage,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not duplicate: $error'),
          backgroundColor: GinataColors.alertTerracotta,
        ),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> property) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete property?'),
        content: Text(
          'Delete "${property['name']}"? Its listing details will be removed. '
          'This cannot be undone.',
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
      await ApiService.deleteProperty(propertyText(property['id']));
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Property removed.'),
          backgroundColor: GinataColors.primary,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not delete: $error'),
          backgroundColor: GinataColors.alertTerracotta,
        ),
      );
    }
  }

  Future<void> _share(Map<String, dynamic> property) => showPropertyShare(context, property);

  Future<void> _copyReport(Map<String, dynamic> property) async {
    final id = propertyText(property['id']);
    try {
      final summary = await ApiService.fetchFinancialSummary(propertyId: id);
      final inventory = await ApiService.fetchPropertyInventory(id);
      final reservations = await ApiService.fetchReservations(propertyId: id);
      final active = propertyActiveReservations(reservations).length;
      final report = StringBuffer()
        ..writeln('GINATA PROPERTY REPORT')
        ..writeln(property['name'] ?? 'Property')
        ..writeln(propertyLocation(property))
        ..writeln()
        ..writeln('RATES')
        ..writeln('  Nightly: ${GinataFormatters.formatKES(property['default_nightly_rate'])}')
        ..writeln('  Cleaning: ${GinataFormatters.formatKES(property['cleaning_fee'])}')
        ..writeln()
        ..writeln('PERFORMANCE')
        ..writeln('  Active reservations: $active')
        ..writeln('  Inventory items: ${inventory.length}')
        ..writeln('  Gross revenue: ${GinataFormatters.formatKES(summary['gross_revenue'])}')
        ..writeln('  Collected: ${GinataFormatters.formatKES(summary['collected_revenue'])}')
        ..writeln('  Pending balance: ${GinataFormatters.formatKES(summary['pending_balance'])}')
        ..writeln('  Expenses: ${GinataFormatters.formatKES(summary['total_expenses'])}')
        ..writeln('  Net operating profit: ${GinataFormatters.formatKES(summary['net_operating_profit'])}')
        ..writeln()
        ..writeln('Availability feed: ${ApiService.propertyFeedUrl(property)}');
      await Clipboard.setData(ClipboardData(text: report.toString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Property report copied to clipboard.'),
          backgroundColor: GinataColors.primary,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not build the report: $error'),
          backgroundColor: GinataColors.alertTerracotta,
        ),
      );
    }
  }

  void _resetFilters() {
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'all';
      _typeFilter = 'all';
      _sortBy = 'newest';
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final sidePadding = width > 1360 ? (width - 1280) / 2 : (width < 640 ? 14.0 : 24.0);
    final grouped = _groupReservations();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        titleSpacing: sidePadding,
        title: const Text(
          'Properties',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
        ),
        actions: [
          IconButton(
            tooltip: 'Share homes',
            icon: const Icon(Icons.ios_share),
            onPressed: _properties.isEmpty ? null : () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => ShareHomes(homes: _properties)),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(right: sidePadding, left: 4),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: GinataColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openWizard(),
              icon: const Icon(Icons.add, size: 17),
              label: Text(width < 480 ? 'Add' : 'Add property'),
            ),
          ),
        ],
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: GinataColors.primaryOf(context),
              ),
            )
          : _error != null && _properties.isEmpty
              ? GErrorState(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  color: GinataColors.primary,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      sidePadding,
                      8,
                      sidePadding,
                      110,
                    ),
                    children: [
                      _buildPortfolioHero(context, grouped),
                      const SizedBox(height: 18),
                      _buildFilterBar(context),
                      const SizedBox(height: 14),
                      _buildResultsHeader(context),
                      const SizedBox(height: 12),
                      if (_filteredProperties.isEmpty)
                        _buildEmpty(context)
                      else if (_viewMode == 'grid')
                        _buildGrid(grouped)
                      else
                        _buildList(grouped),
                    ],
                  ),
                ),
    );
  }

  Widget _buildPortfolioHero(
    BuildContext context,
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    final activeCount = _properties.where((property) {
      final status = propertyText(property['status']).ifEmpty('active');
      return status == 'active';
    }).length;
    final occupancy = _portfolioOccupancy(grouped);
    final maintenance = _properties.where(
      (property) => propertyText(property['status']) == 'maintenance',
    ).length;

    return Container(
      decoration: BoxDecoration(
        gradient: GinataColors.portfolioGradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: GinataColors.primary.withValues(alpha: 0.12),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -50,
            top: -70,
            child: Container(
              width: 210,
              height: 210,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.32),
              ),
            ),
          ),
          Positioned(
            right: 70,
            bottom: -85,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: GinataColors.secondary.withValues(alpha: 0.08),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: GinataColors.primary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.villa_outlined,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'GINATA PORTFOLIO',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.6,
                        color: GinataColors.primary.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  _properties.isEmpty
                      ? 'Your first home starts here.'
                      : 'Every home, every booking, one view.',
                  style: const TextStyle(
                    fontSize: 25,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    color: GinataColors.primary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Open a home to see its calendar, gallery, finances, '
                  'inventory and guest stays — or add another property.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _PortfolioPill(
                      icon: Icons.home_work_outlined,
                      value: '${_properties.length}',
                      label: _properties.length == 1 ? 'home' : 'homes',
                    ),
                    _PortfolioPill(
                      icon: Icons.check_circle_outline,
                      value: '$activeCount',
                      label: 'active',
                    ),
                    _PortfolioPill(
                      icon: Icons.event_available_outlined,
                      value: '$_upcomingStays',
                      label: 'stays · 30d',
                    ),
                    _PortfolioPill(
                      icon: Icons.percent_rounded,
                      value: '${occupancy.toStringAsFixed(0)}%',
                      label: 'occupancy · 30d',
                    ),
                    if (maintenance > 0)
                      _PortfolioPill(
                        icon: Icons.handyman_outlined,
                        value: '$maintenance',
                        label: 'needs attention',
                        accent: GinataColors.warningOchre,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: GinataColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _openWizard(),
                      icon: const Icon(Icons.add_home_work_outlined, size: 18),
                      label: const Text(
                        'Add property',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GinataColors.primary,
                        backgroundColor: Colors.white.withValues(alpha: 0.6),
                        side: BorderSide(
                          color: GinataColors.primary.withValues(alpha: 0.28),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: widget.onNewBooking ??
                          () {
                            if (_properties.isEmpty) {
                              _openWizard();
                              return;
                            }
                            _bookProperty(_properties.first);
                          },
                      icon: const Icon(Icons.add_task, size: 18),
                      label: const Text(
                        'New booking',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    final counts = <String, int>{'all': _properties.length};
    for (final property in _properties) {
      final status = propertyText(property['status']).ifEmpty('active');
      counts[status] = (counts[status] ?? 0) + 1;
    }
    final hasFilters = _statusFilter != 'all' ||
        _typeFilter != 'all' ||
        _sortBy != 'newest' ||
        _searchQuery.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (value) => setState(() => _searchQuery = value),
                decoration: InputDecoration(
                  hintText: 'Search homes, cities, amenities…',
                  prefixIcon: Icon(
                    Icons.search,
                    size: 20,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                  filled: true,
                  fillColor: GinataColors.surfaceOf(context),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: GinataColors.outlineVariantOf(context),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: GinataColors.outlineVariantOf(context),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _ViewToggle(
              mode: _viewMode,
              onChanged: (mode) => setState(() => _viewMode = mode),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final status in const [
                'all',
                'active',
                'inactive',
                'maintenance',
                'archived',
              ]) ...[
                _StatusFilterChip(
                  label: status == 'all'
                      ? 'All'
                      : kPropertyStatusLabels[status] ?? status,
                  count: counts[status] ?? 0,
                  selected: _statusFilter == status,
                  color: status == 'all'
                      ? GinataColors.primary
                      : propertyStatusColor(status),
                  onTap: () => setState(() => _statusFilter = status),
                ),
                const SizedBox(width: 7),
              ],
              PopupMenuButton<String>(
                tooltip: 'Filter by property type',
                initialValue: _typeFilter,
                onSelected: (value) => setState(() => _typeFilter = value),
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'all', child: Text('All types')),
                  for (final type in kPropertyTypeLabels.keys)
                    PopupMenuItem(
                      value: type,
                      child: Text(kPropertyTypeLabels[type] ?? type),
                    ),
                ],
                child: _FilterPill(
                  icon: Icons.home_work_outlined,
                  label: _typeFilter == 'all'
                      ? 'Type'
                      : kPropertyTypeLabels[_typeFilter] ?? _typeFilter,
                  active: _typeFilter != 'all',
                ),
              ),
              const SizedBox(width: 7),
              PopupMenuButton<String>(
                tooltip: 'Sort homes',
                initialValue: _sortBy,
                onSelected: (value) => setState(() => _sortBy = value),
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'newest', child: Text('Newest first')),
                  PopupMenuItem(value: 'oldest', child: Text('Oldest first')),
                  PopupMenuItem(value: 'name', child: Text('Name A–Z')),
                  PopupMenuItem(
                    value: 'price_low',
                    child: Text('Rate: low to high'),
                  ),
                  PopupMenuItem(
                    value: 'price_high',
                    child: Text('Rate: high to low'),
                  ),
                ],
                child: _FilterPill(
                  icon: Icons.sort,
                  label: switch (_sortBy) {
                    'oldest' => 'Oldest',
                    'name' => 'A–Z',
                    'price_low' => 'Rate ↑',
                    'price_high' => 'Rate ↓',
                    _ => 'Newest',
                  },
                  active: _sortBy != 'newest',
                ),
              ),
              if (hasFilters) ...[
                const SizedBox(width: 7),
                TextButton.icon(
                  onPressed: _resetFilters,
                  icon: const Icon(Icons.restart_alt, size: 16),
                  label: const Text('Reset'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResultsHeader(BuildContext context) {
    final total = _properties.length;
    final shown = _filteredProperties.length;
    return Row(
      children: [
        Expanded(
          child: Text(
            shown == total ? '$total ${total == 1 ? 'home' : 'homes'}' : '$shown of $total homes',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ),
        Text(
          _viewMode == 'grid' ? 'Tap a home to open it' : 'Compact view',
          style: TextStyle(
            fontSize: 11,
            color: GinataColors.textMutedOf(context),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context) {
    if (_properties.isEmpty) {
      return GEmptyState(
        icon: Icons.villa_outlined,
        title: 'Add your first property',
        message: 'Create a home to manage its calendar, rates, gallery, '
            'inventory, expenses and guest stays in one place.',
        action: FilledButton.icon(
          onPressed: () => _openWizard(),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add property'),
        ),
      );
    }
    return GEmptyState(
      icon: Icons.search_off,
      title: 'No homes match those filters',
      message: 'Try a different search or reset the filters to see your '
          'whole portfolio.',
      action: TextButton.icon(
        onPressed: _resetFilters,
        icon: const Icon(Icons.restart_alt),
        label: const Text('Reset filters'),
      ),
    );
  }

  Widget _buildGrid(Map<String, List<Map<String, dynamic>>> grouped) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1080
            ? 3
            : constraints.maxWidth >= 720
                ? 2
                : 1;
        const gap = 16.0;
        final cardWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final property in _filteredProperties)
              SizedBox(
                width: cardWidth,
                child: _PropertyCard(
                  blocks: _blocks.where((b) => b['property_id'] == property['id']).toList(),
                  property: property,
                  reservations:
                      grouped[propertyText(property['id'])] ?? const [],
                  onOpen: () => _openWorkspace(property),
                  onBook: () => _bookProperty(property),
                  onAction: (action) => _handleAction(action, property),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildList(Map<String, List<Map<String, dynamic>>> grouped) {
    return Column(
      children: [
        for (final property in _filteredProperties) ...[
          _PropertyListTile(
            property: property,
            reservations: grouped[propertyText(property['id'])] ?? const [],
            onOpen: () => _openWorkspace(property),
            onBook: () => _bookProperty(property),
            onAction: (action) => _handleAction(action, property),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _PortfolioPill extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final Color? accent;

  const _PortfolioPill({
    required this.icon,
    required this.value,
    required this.label,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? GinataColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.66),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: color.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color.withValues(alpha: 0.9)),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _StatusFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.12)
              : GinataColors.surfaceOf(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.55)
                : GinataColors.outlineVariantOf(context),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? color : GinataColors.textSecondaryOf(context),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: color.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;

  const _FilterPill({
    required this.icon,
    required this.label,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: active
            ? GinataColors.secondaryContainer.withValues(alpha: 0.55)
            : GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active
              ? GinataColors.secondary.withValues(alpha: 0.35)
              : GinataColors.outlineVariantOf(context),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: GinataColors.secondaryOf(context)),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: active
                  ? GinataColors.secondaryOf(context)
                  : GinataColors.textSecondaryOf(context),
            ),
          ),
          const SizedBox(width: 3),
          Icon(
            Icons.keyboard_arrow_down,
            size: 15,
            color: GinataColors.textMutedOf(context),
          ),
        ],
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  final String mode;
  final ValueChanged<String> onChanged;

  const _ViewToggle({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
      ),
      child: Row(
        children: [
          _toggleButton(Icons.grid_view_rounded, 'grid', 'Grid view'),
          _toggleButton(Icons.view_agenda_outlined, 'list', 'List view'),
        ],
      ),
    );
  }

  Widget _toggleButton(IconData icon, String value, String tooltip) {
    final selected = mode == value;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => onChanged(value),
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? GinataColors.primary.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 17,
            color: selected
                ? GinataColors.primary
                : GinataColors.textMuted,
          ),
        ),
      ),
    );
  }
}

List<PopupMenuEntry<String>> _propertyMenuItems() {
  PopupMenuItem<String> item(
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color ?? GinataColors.secondary),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: color ?? GinataColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  return [
    item('open', Icons.open_in_new, 'Open property'),
    item('edit', Icons.edit_outlined, 'Edit details'),
    item('book', Icons.add_task, 'New booking'),
    item('inventory', Icons.inventory_2_outlined, 'Inventory'),
    item('sync', Icons.sync, 'iCal channels'),
    item('availability', Icons.calendar_month_outlined, 'Availability'),
    item('performance', Icons.insights_outlined, 'Performance'),
    item('expenses', Icons.payments_outlined, 'Expenses'),
    item('duplicate', Icons.copy_all_outlined, 'Duplicate'),
    item('share', Icons.ios_share, 'Share listing'),
    item('report', Icons.summarize_outlined, 'Copy report'),
    const PopupMenuDivider(),
    item(
      'delete',
      Icons.delete_outline,
      'Delete property',
      color: GinataColors.alertTerracotta,
    ),
  ];
}

class _PropertyListTile extends StatelessWidget {
  final Map<String, dynamic> property;
  final List<Map<String, dynamic>> reservations;
  final VoidCallback onOpen;
  final VoidCallback onBook;
  final ValueChanged<String> onAction;

  const _PropertyListTile({
    required this.property,
    required this.reservations,
    required this.onOpen,
    required this.onBook,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final photos = propertyGallery(property);
    final status = propertyText(property['status']).ifEmpty('active');
    final statusColor = propertyStatusColor(status);
    final type =
        kPropertyTypeLabels[propertyText(property['property_type'])] ?? 'Home';
    final today = propertyDay(DateTime.now());
    var bookedDays = 0;
    for (var index = 0; index < 14; index++) {
      final day = today.add(Duration(days: index));
      if (reservations.any((reservation) => propertyCoversDay(reservation, day))) {
        bookedDays++;
      }
    }

    return Material(
      color: GinataColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: GinataColors.outlineVariantOf(context)),
          ),
          child: LayoutBuilder(builder: (context, bounds) {
            final narrow = bounds.maxWidth < 490 || MediaQuery.textScalerOf(context).scale(14) > 17;
            final summary = Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: narrow ? 58 : 94,
                  height: 88,
                  child: photos.isEmpty
                      ? Container(
                          color: GinataColors.surfaceContainerOf(context),
                          child: Icon(
                            Icons.villa_outlined,
                            color: GinataColors.primaryOf(context),
                          ),
                        )
                      : Image.network(
                          photos.first,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: GinataColors.surfaceContainerOf(context),
                            child: Icon(
                              Icons.villa_outlined,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            propertyText(property['name']).ifEmpty('Untitled home'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            kPropertyStatusLabels[status] ?? status,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      propertyLocation(property),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 10,
                      runSpacing: 3,
                      children: [
                        _inlineSpec(Icons.bed_outlined, '${property['bedrooms'] ?? '—'}'),
                        _inlineSpec(Icons.bathtub_outlined, '${property['bathrooms'] ?? '—'}'),
                        _inlineSpec(Icons.people_outline, '${property['max_guests'] ?? '—'}'),
                        Text(
                          '$bookedDays/14 nights booked',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: GinataColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
            ]);
            final actions = Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    GinataFormatters.formatKES(property['default_nightly_rate']),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Text(
                    'per night · $type',
                    style: TextStyle(
                      fontSize: 9,
                      color: GinataColors.textMutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: onBook,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                        ),
                        child: const Text(
                          'Book',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Property actions',
                        padding: EdgeInsets.zero,
                        iconSize: 19,
                        onSelected: onAction,
                        itemBuilder: (_) => _propertyMenuItems(),
                        icon: Icon(
                          Icons.more_horiz,
                          color: GinataColors.textSecondaryOf(context),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            if (narrow) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                summary, const SizedBox(height: 8), actions,
              ]);
            }
            return Row(children: [Expanded(child: summary), actions]);
          }),
        ),
      ),
    );
  }

  Widget _inlineSpec(IconData icon, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: GinataColors.textMuted),
        const SizedBox(width: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: GinataColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _PropertyCard extends StatefulWidget {
  final List<Map<String, dynamic>> blocks;
  final Map<String, dynamic> property;
  final List<Map<String, dynamic>> reservations;
  final VoidCallback onOpen;
  final VoidCallback onBook;
  final ValueChanged<String> onAction;

  const _PropertyCard({
    required this.blocks,
    required this.property,
    required this.reservations,
    required this.onOpen,
    required this.onBook,
    required this.onAction,
  });

  @override
  State<_PropertyCard> createState() => _PropertyCardState();
}

class _PropertyCardState extends State<_PropertyCard> {
  int _page = 0;

  @override
  void didUpdateWidget(covariant _PropertyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (propertyText(oldWidget.property['id']) !=
        propertyText(widget.property['id'])) {
      _page = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final property = widget.property;
    final photos = propertyGallery(property);
    final status = propertyText(property['status']).ifEmpty('active');
    final statusColor = propertyStatusColor(status);
    final type =
        kPropertyTypeLabels[propertyText(property['property_type'])] ?? 'Home';
    final amenities = (property['amenities'] is List
            ? property['amenities'] as List
            : const [])
        .map(propertyText)
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    final units = property['units'] is List
        ? (property['units'] as List).length
        : 0;
    final today = propertyDay(DateTime.now());
    var bookedDays = 0;
    for (var index = 0; index < 14; index++) {
      final day = today.add(Duration(days: index));
      if (widget.reservations
          .any((reservation) => propertyCoversDay(reservation, day))) {
        bookedDays++;
      }
    }
    final airbnb = propertyText(property['airbnb_ical_url']).trim().isNotEmpty;
    final booking =
        propertyText(property['booking_com_ical_url']).trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.9),
        ),
        boxShadow: const [GinataDesign.shadowSm],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 178,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photos.isEmpty)
                  Container(
                    decoration: const BoxDecoration(
                      gradient: GinataColors.portfolioGradient,
                    ),
                    child: Center(
                      child: Icon(
                        Icons.villa_outlined,
                        size: 50,
                        color: GinataColors.primary.withValues(alpha: 0.4),
                      ),
                    ),
                  )
                else
                  PageView.builder(
                    itemCount: photos.length,
                    onPageChanged: (value) => setState(() => _page = value),
                    itemBuilder: (context, index) => GestureDetector(
                      onTap: widget.onOpen,
                      child: Image.network(
                        photos[index],
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          decoration: const BoxDecoration(
                            gradient: GinataColors.portfolioGradient,
                          ),
                          child: Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: GinataColors.primary.withValues(alpha: 0.4),
                            ),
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
                          Colors.black.withValues(alpha: 0.18),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.24),
                        ],
                        stops: const [0, 0.45, 1],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(7),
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
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.photo_library_outlined,
                          size: 12,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${photos.length}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (photos.length > 1)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 9,
                    child: Row(
                      children: [
                        for (var index = 0; index < photos.length; index++)
                          Expanded(
                            child: Container(
                              height: 3,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: index == _page
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.38),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
                            propertyText(property['name']).ifEmpty('Untitled home'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: GinataColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Icon(
                                Icons.place_outlined,
                                size: 13,
                                color: GinataColors.textMutedOf(context),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  propertyLocation(property),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: GinataColors.textSecondaryOf(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Property actions',
                      icon: Icon(
                        Icons.more_horiz,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                      onSelected: widget.onAction,
                      itemBuilder: (_) => _propertyMenuItems(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (property['bedrooms'] != null)
                    _CardSpec(
                      icon: Icons.bed_outlined,
                      label: '${property['bedrooms']} ${property['bedrooms'] == 1 ? 'bedroom' : 'bedrooms'}',
                    ),
                    if (property['bathrooms'] != null)
                    _CardSpec(
                      icon: Icons.bathtub_outlined,
                      label: '${property['bathrooms']} ${property['bathrooms'] == 1 ? 'bath' : 'baths'}',
                    ),
                    if (property['max_guests'] != null)
                    _CardSpec(
                      icon: Icons.people_outline,
                      label: '${property['max_guests']} ${property['max_guests'] == 1 ? 'guest' : 'guests'}',
                    ),
                    if (units > 0)
                      _CardSpec(
                        icon: Icons.meeting_room_outlined,
                        label: '$units ${units == 1 ? 'unit' : 'units'}',
                      ),
                  ],
                ),
                if (amenities.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final amenity in amenities.take(3))
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: GinataColors.surfaceContainerLowOf(context),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            amenity,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                        ),
                      if (amenities.length > 3)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: GinataColors.secondaryContainer
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '+${amenities.length - 3}',
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: GinataColors.onSecondaryContainer,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                _MiniAvailability(
                  blocks: widget.blocks,
                  reservations: widget.reservations,
                  bookedDays: bookedDays,
                  onTap: widget.onOpen,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            GinataFormatters.formatKES(
                              property['default_nightly_rate'],
                            ),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: GinataColors.primary,
                            ),
                          ),
                          Text(
                            '$type · per night',
                            style: TextStyle(
                              fontSize: 9,
                              color: GinataColors.textMutedOf(context),
                            ),
                          ),
                          if (airbnb || booking) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  Icons.sync,
                                  size: 11,
                                  color: GinataColors.successSage
                                      .withValues(alpha: 0.85),
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    [
                                      if (airbnb) 'Airbnb',
                                      if (booking) 'Booking.com',
                                    ].join(' + '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                      color: GinataColors.successSage,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onBook,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text(
                        'Book',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 2),
                    FilledButton(
                      onPressed: widget.onOpen,
                      style: FilledButton.styleFrom(
                        backgroundColor: GinataColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                      child: const Text(
                        'Open',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CardSpec extends StatelessWidget {
  final IconData icon;
  final String label;

  const _CardSpec({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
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
          Icon(
            icon,
            size: 12,
            color: GinataColors.secondaryOf(context),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: GinataColors.textSecondaryOf(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniAvailability extends StatelessWidget {
  final List<Map<String, dynamic>> blocks;
  final List<Map<String, dynamic>> reservations;
  final int bookedDays;
  final VoidCallback onTap;

  const _MiniAvailability({
    required this.blocks,
    required this.reservations,
    required this.bookedDays,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final today = propertyDay(DateTime.now());
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Next 14 days',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
                const Spacer(),
                Text(
                  '$bookedDays booked',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: bookedDays == 0
                        ? GinataColors.successSage
                        : GinataColors.secondaryOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (var index = 0; index < 14; index++)
                  Expanded(
                    child: _dayCell(
                      context,
                      today.add(Duration(days: index)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime day) {
    final booked = reservations
        .any((reservation) => propertyCoversDay(reservation, day));
    final isToday = propertyDay(DateTime.now()) == day;
    final blocked = blocks.any((b) => propertyCoversDay(b, day));
    final state = booked ? 'Booked' : blocked ? 'Blocked' : 'Available';
    final label = '${day.day}/${day.month} · $state';
    return Tooltip(
      message: label,
      child: Container(
        height: 18,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(
          color: blocked && !booked ? GinataColors.warningOchre : booked
              ? GinataColors.primary.withValues(alpha: 0.82)
              : GinataColors.surfaceContainerHighOf(context),
          borderRadius: BorderRadius.circular(3),
          border: isToday
              ? Border.all(color: GinataColors.brassGold, width: 1.2)
              : null,
        ),
      ),
    );
  }
}


