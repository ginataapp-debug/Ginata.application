import '../services/workspace_updates.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';
// ==========================================
// PROPERTY INVENTORY MANAGEMENT DIALOG
// ==========================================
class PropertyInventoryDialog extends StatefulWidget {
  final dynamic property;

  const PropertyInventoryDialog({required this.property, super.key});

  @override
  State<PropertyInventoryDialog> createState() => PropertyInventoryDialogState();
}

class PropertyInventoryDialogState extends State<PropertyInventoryDialog> {
  bool _loading = true;
  List<dynamic> _items = [];
  bool _showAddForm = false;

  final _nameCtrl = TextEditingController();
  final _roomCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _costCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _category = 'Furniture';
  String _condition = 'Excellent';
  bool _isSaving = false;

  final List<String> _categories = ['Furniture', 'Linen', 'Electronics', 'Kitchenware', 'Bath & Amenities', 'Decor', 'Other'];
  final List<String> _conditions = ['Excellent', 'Good', 'Fair', 'Damaged', 'Needs Replacement'];

  @override
  void initState() {
    super.initState();
    _fetchInventory();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _roomCtrl.dispose();
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchInventory() async {
    setState(() => _loading = true);
    try {
      final items = await ApiService.fetchPropertyInventory(widget.property['id'].toString());
      if (mounted) {
        setState(() {
          _items = items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveItem() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    setState(() => _isSaving = true);

    try {
      final propId = widget.property['id'].toString();
      await ApiService.createInventoryItem(propId, {
        'property_id': propId,
        'name': _nameCtrl.text.trim(),
        'category': _category,
        'quantity': int.tryParse(_qtyCtrl.text.trim()) ?? 1,
        'condition': _condition,
        'room_location': _roomCtrl.text.trim().isEmpty ? null : _roomCtrl.text.trim(),
        'replacement_cost_kes': double.tryParse(_costCtrl.text.trim()),
        'notes': _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      });

      _nameCtrl.clear();
      _costCtrl.clear();
      _notesCtrl.clear();
      setState(() {
        _showAddForm = false;
        _isSaving = false;
      });
      _fetchInventory();
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error saving item: $e')));
      }
    }
  }

  Future<void> _deleteItem(String itemId) async {
    try {
      await ApiService.deleteInventoryItem(widget.property['id'].toString(), itemId);
      _fetchInventory();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error deleting item: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final compact = MediaQuery.sizeOf(context).width < 480;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 680, maxHeight: screenHeight * 0.9),
        child: Padding(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: GinataColors.secondaryContainer.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.inventory_2_outlined, color: GinataColors.primaryOf(context), size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Inventory: ${widget.property['name'] ?? "Estate"}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), overflow: TextOverflow.ellipsis),
                              const Text('Track items, condition, and replacement costs', style: TextStyle(fontSize: 11, color: Colors.grey), overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // Action Bar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_items.length} Tracked Items', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: GinataColors.textPrimaryOf(context))),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _showAddForm ? Colors.grey : GinataColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    icon: Icon(_showAddForm ? Icons.close : Icons.add, size: 16),
                    label: Text(_showAddForm ? 'Cancel' : 'Add Item', style: const TextStyle(fontSize: 12)),
                    onPressed: () => setState(() => _showAddForm = !_showAddForm),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Scrollable Area containing Add Form and Items List
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_showAddForm) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: GinataColors.surfaceSubduedOf(context),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: GinataColors.outlineVariantOf(context),
                            ),
                          ),
                          child: Column(
                            children: [
                              TextField(
                                controller: _nameCtrl,
                                decoration: const InputDecoration(labelText: 'Item Name *', hintText: 'e.g. Smart TV, Linen Set, Coffee Machine'),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _category,
                                      decoration: const InputDecoration(labelText: 'Category'),
                                      items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
                                      onChanged: (val) => setState(() => _category = val ?? _category),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  SizedBox(
                                    width: 80,
                                    child: TextField(
                                      controller: _qtyCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Qty', hintText: '1'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _roomCtrl,
                                decoration: const InputDecoration(labelText: 'Room Location', hintText: 'e.g. Master Suite, Kitchen, Lounge'),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _condition,
                                      decoration: const InputDecoration(labelText: 'Condition'),
                                      items: _conditions.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
                                      onChanged: (val) => setState(() => _condition = val ?? _condition),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _costCtrl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(labelText: 'Cost (KES)', prefixText: 'KES ', hintText: '0'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _notesCtrl,
                                decoration: const InputDecoration(labelText: 'Notes / Serial No.', hintText: 'Model SN or warranty details'),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: GinataColors.primary,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                  ),
                                  onPressed: _isSaving ? null : _saveItem,
                                  child: _isSaving
                                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                      : const Text('Save Inventory Item', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _loading
                          ? Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: GinataColors.primaryOf(context))))
                          : _items.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.inventory_2_outlined, size: 40, color: Colors.grey.shade400),
                                        const SizedBox(height: 8),
                                        const Text('No inventory items logged yet.', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
                                        const SizedBox(height: 4),
                                        const Text('Click "Add Item" above to track linens, furniture, and appliances.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                            itemCount: _items.length,
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final item = _items[i];
                              final cond = item['condition'] ?? 'Good';
                              final cost = item['replacement_cost_kes'];

                              return ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: GinataColors.secondaryContainer.withValues(alpha: 0.4),
                                  child: Text('${item['quantity'] ?? 1}x', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: GinataColors.primaryOf(context))),
                                ),
                                title: Text(item['name'] ?? 'Item', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                subtitle: Text(
                                  '${item['category'] ?? ''} • ${item['room_location'] ?? 'House'} ${cost != null ? "• Rep: ${GinataFormatters.formatKES(cost)}" : ""}',
                                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: _getConditionColor(cond).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        cond,
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: _getConditionColor(cond)),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 18, color: Colors.grey),
                                      onPressed: () => _deleteItem(item['id'].toString()),
                                      tooltip: 'Remove',
                                    ),
                                  ],
                                ),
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

  Color _getConditionColor(String cond) {
    switch (cond.toLowerCase()) {
      case 'excellent':
        return Colors.green;
      case 'good':
        return Colors.teal;
      case 'fair':
        return Colors.amber.shade800;
      case 'damaged':
      case 'needs replacement':
        return GinataColors.alertTerracotta;
      default:
        return Colors.blueGrey;
    }
  }
}

// ==========================================
// AIRBNB & BOOKING.COM ICAL SYNC MODAL
// ==========================================
class PropertySyncDialog extends StatefulWidget {
  final dynamic property;
  final VoidCallback onUpdated;

  const PropertySyncDialog({required this.property, required this.onUpdated, super.key});

  @override
  State<PropertySyncDialog> createState() => PropertySyncDialogState();
}

class PropertySyncDialogState extends State<PropertySyncDialog> {
  late TextEditingController _airbnbCtrl;
  late TextEditingController _bookingCtrl;
  bool _saving = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _airbnbCtrl = TextEditingController(text: widget.property['airbnb_ical_url']?.toString() ?? '');
    _bookingCtrl = TextEditingController(text: widget.property['booking_com_ical_url']?.toString() ?? '');
  }

  @override
  void dispose() {
    _airbnbCtrl.dispose();
    _bookingCtrl.dispose();
    super.dispose();
  }

  String get _exportFeedUrl => ApiService.propertyFeedUrl(widget.property);

  Future<void> _saveIcalUrls() async {
    setState(() => _saving = true);
    try {
      final propId = widget.property['id'].toString();
      await ApiService.updateProperty(propId, {
        'airbnb_ical_url': _airbnbCtrl.text.trim().isEmpty ? null : _airbnbCtrl.text.trim(),
        'booking_com_ical_url': _bookingCtrl.text.trim().isEmpty ? null : _bookingCtrl.text.trim(),
      });
      widget.onUpdated();
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('iCal feeds saved!'), backgroundColor: GinataColors.primary),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    try {
      final propId = widget.property['id'].toString();
      final res = await ApiService.syncPropertyChannels(propId);
      widget.onUpdated();
      if (mounted) {
        setState(() => _syncing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message'] ?? 'Calendar sync completed!'), backgroundColor: GinataColors.primary),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _syncing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sync error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 480;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 16 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: GinataColors.secondaryContainer.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.sync_alt, color: GinataColors.primaryOf(context), size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Channel Calendar Sync (iCal)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15), overflow: TextOverflow.ellipsis),
                              Text(widget.property['name'] ?? 'Property', style: const TextStyle(fontSize: 11, color: Colors.grey), overflow: TextOverflow.ellipsis),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),

              // Export Feed (Ginata to OTA)
              Text('1. Export Feed (Paste this into Airbnb & Booking.com)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: GinataColors.textPrimaryOf(context))),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: GinataColors.surfaceSubduedOf(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: GinataColors.outlineVariantOf(context)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _exportFeedUrl,
                        style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: GinataColors.textPrimaryOf(context)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.copy, size: 16, color: GinataColors.primaryOf(context)),
                      tooltip: 'Copy Feed URL',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _exportFeedUrl));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Feed URL copied to clipboard!'), duration: Duration(seconds: 2)),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Import Feeds (OTA to Ginata)
              Text('2. Import Feeds (Paste links from Airbnb / Booking.com here)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: GinataColors.textPrimaryOf(context))),
              const SizedBox(height: 10),
              TextField(
                controller: _airbnbCtrl,
                decoration: const InputDecoration(
                  labelText: 'Airbnb iCal Feed URL',
                  hintText: 'https://www.airbnb.com/calendar/ical/...',
                  prefixIcon: Icon(Icons.home_work_outlined, size: 16, color: Color(0xFFFF5A5F)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _bookingCtrl,
                decoration: const InputDecoration(
                  labelText: 'Booking.com iCal Feed URL',
                  hintText: 'https://admin.booking.com/hotel/hoteladmin/ical.html?...',
                  prefixIcon: Icon(Icons.hotel, size: 16, color: Color(0xFF003580)),
                ),
              ),
              const SizedBox(height: 20),

              // Actions
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: _syncing
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync, size: 16),
                    label: const Text('Sync Channels Now', style: TextStyle(fontSize: 12)),
                    onPressed: _syncing ? null : _syncNow,
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GinataColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: _saving ? null : _saveIcalUrls,
                    child: _saving
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Save Feeds'),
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

// ==========================================
// HOST TOOL 1 — AVAILABILITY / UPCOMING STAYS
// ==========================================
class PropertyAvailabilityDialog extends StatefulWidget {
  final dynamic property;
  const PropertyAvailabilityDialog({required this.property, super.key});

  @override
  State<PropertyAvailabilityDialog> createState() => PropertyAvailabilityDialogState();
}

class PropertyAvailabilityDialogState extends State<PropertyAvailabilityDialog> {
  bool _loading = true;
  List<dynamic> _stays = [];
  bool _availabilityError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final calendar = await ApiService.fetchPropertyCalendar(widget.property['id'].toString());
      final stays = [
        for (final stay in calendar['slots'])
          {...stay, 'primary_guest': {'first_name': stay['guest_name']}},
        for (final block in calendar['external_blocks'])
          {'check_in_date': block['start_date'], 'check_out_date': block['end_date'],
           'primary_guest': {'first_name': 'Blocked'}, 'reservation_status': 'blocked'},
      ];
      stays.sort((a, b) {
        final da = DateTime.tryParse(a['check_in_date']?.toString() ?? '') ?? DateTime(2100);
        final db = DateTime.tryParse(b['check_in_date']?.toString() ?? '') ?? DateTime(2100);
        return da.compareTo(db);
      });
      if (mounted) setState(() { _stays = stays; _availabilityError = false; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _availabilityError = true; _loading = false; });
    }
  }

  DateTime? _parse(dynamic v) => DateTime.tryParse(v?.toString() ?? '');

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final upcoming = _stays.where((s) {
      final out = _parse(s['check_out_date']);
      return s['reservation_status'] != 'blocked' && out != null && out.isAfter(today);
    }).toList();
    final nextIn = upcoming.isNotEmpty ? _parse(upcoming.first['check_in_date']) : null;
    final df = DateFormat('EEE, dd MMM yyyy');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: const Color(0xFF1D4ED8).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.event_available, color: Color(0xFF1D4ED8), size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Availability & Stays', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text(widget.property['name']?.toString() ?? 'Property', style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF1D4ED8), Color(0xFF3B82F6)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${upcoming.length}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                          const Text('Upcoming / active stays', style: TextStyle(fontSize: 11, color: Colors.white70)),
                        ],
                      ),
                    ),
                    if (nextIn != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('NEXT CHECK-IN', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1, color: Colors.white70)),
                          const SizedBox(height: 3),
                          Text(df.format(nextIn), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _loading
                    ? Center(child: CircularProgressIndicator(color: GinataColors.primaryOf(context)))
                    : _availabilityError
                        ? Center(child: TextButton(onPressed: _load, child: const Text('Retry availability')))
                    : _stays.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.event_busy, size: 44, color: Colors.grey.shade400),
                                const SizedBox(height: 10),
                                Text('No stays booked yet', style: TextStyle(fontWeight: FontWeight.bold, color: GinataColors.textPrimaryOf(context))),
                                const SizedBox(height: 4),
                                Text('This property is fully available. Create a booking to fill the calendar.', style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)), textAlign: TextAlign.center),
                              ],
                            ),
                          )
                        : ListView.separated(
                            itemCount: _stays.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final s = _stays[i];
                              final inD = _parse(s['check_in_date']);
                              final outD = _parse(s['check_out_date']);
                              final nights = (inD != null && outD != null) ? outD.difference(inD).inDays : 0;
                              final guest = s['primary_guest'];
                              final guestName = guest is Map ? '${guest['first_name'] ?? ''} ${guest['last_name'] ?? ''}'.trim() : 'Guest';
                              final status = (s['reservation_status'] ?? 'confirmed').toString();
                              final isPast = outD != null && outD.isBefore(today);
                              final statusColor = isPast
                                  ? GinataColors.textMutedOf(context)
                                  : status == 'checked_in'
                                      ? GinataColors.successSage
                                      : const Color(0xFF1D4ED8);
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: GinataColors.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.5)),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 4,
                                      height: 44,
                                      decoration: BoxDecoration(color: statusColor, borderRadius: BorderRadius.circular(4)),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(guestName.isEmpty ? 'Guest' : guestName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), overflow: TextOverflow.ellipsis),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${inD != null ? df.format(inD) : '?'}  →  ${outD != null ? df.format(outD) : '?'}',
                                            style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context)),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                                          child: Text(isPast ? 'completed' : status.replaceAll('_', ' '), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: statusColor)),
                                        ),
                                        const SizedBox(height: 4),
                                        Text('$nights ${nights == 1 ? "night" : "nights"}', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: GinataColors.textSecondaryOf(context))),
                                      ],
                                    ),
                                  ],
                                ),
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
}

// ==========================================
// HOST TOOL 2 — PERFORMANCE & REVENUE
// ==========================================
class PropertyPerformanceDialog extends StatefulWidget {
  final dynamic property;
  const PropertyPerformanceDialog({required this.property, super.key});

  @override
  State<PropertyPerformanceDialog> createState() => PropertyPerformanceDialogState();
}

class PropertyPerformanceDialogState extends State<PropertyPerformanceDialog> with VisibleWorkspaceRead<PropertyPerformanceDialog> {
  @override
  Future<void> readVisibleData() async {
    if (_loading) return;
    await _load(quiet: true);
  }


  bool _loading = true;
  Map<String, dynamic> _summary = {};
  int _bookings = 0;
  int _activeBookings = 0;
  int _totalNights = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    final propId = widget.property['id'].toString();
    try {
      final results = await Future.wait([
        ApiService.fetchFinancialSummary(propertyId: propId),
        ApiService.fetchReservations(propertyId: propId),
      ]);
      final summary = results[0] as Map<String, dynamic>;
      final reservations = results[1] as List<dynamic>;
      int active = 0, nights = 0;
      for (final r in reservations) {
        if (r['reservation_status'] == 'cancelled') continue;
        active++;
        final inD = DateTime.tryParse(r['check_in_date']?.toString() ?? '');
        final outD = DateTime.tryParse(r['check_out_date']?.toString() ?? '');
        if (inD != null && outD != null) nights += outD.difference(inD).inDays;
      }
      if (mounted) {
        setState(() {
          _summary = summary;
          _bookings = reservations.length;
          _activeBookings = active;
          _totalNights = nights < 0 ? 0 : nights;
          _loading = false;
        });
      }
    } catch (_) {
      if (quiet) return;
      if (mounted) setState(() => _loading = false);
    }
  }

  double _num(String key) => double.tryParse(_summary[key]?.toString() ?? '0') ?? 0.0;

  Widget _metric(String label, String value, IconData icon, Color color, {String? sub}) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: GinataColors.textSecondaryOf(context)), overflow: TextOverflow.ellipsis)),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color))),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 9, color: GinataColors.textMutedOf(context))),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gross = _num('gross_revenue');
    final collected = _num('collected_revenue');
    final pending = _num('pending_balance');
    final expenses = _num('total_expenses');
    final commissions = _num('total_agent_commissions');
    final net = _num('net_operating_profit');
    final collectionRate = gross > 0 ? (collected / gross).clamp(0.0, 1.0) : 0.0;
    final avgNightly = _totalNights > 0 ? gross / _totalNights : 0.0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 600, maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: GinataColors.successSage.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.insights, color: GinataColors.successSage, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Performance & Revenue', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text(widget.property['name']?.toString() ?? 'Property', style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? Center(child: CircularProgressIndicator(color: GinataColors.primaryOf(context)))
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: [GinataColors.primary, GinataColors.primaryContainer]),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('NET OPERATING PROFIT', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: Colors.white70)),
                                  const SizedBox(height: 6),
                                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(GinataFormatters.formatKES(net), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white))),
                                  const SizedBox(height: 4),
                                  Text('Gross ${GinataFormatters.formatKES(gross)} − expenses ${GinataFormatters.formatKES(expenses)} − commissions ${GinataFormatters.formatKES(commissions)}', style: const TextStyle(fontSize: 10, color: Colors.white70)),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            GridView.count(
                              crossAxisCount: 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 1.5,
                              children: [
                                _metric('Gross Revenue', GinataFormatters.formatKES(gross), Icons.trending_up, GinataColors.primary),
                                _metric('Collected', GinataFormatters.formatKES(collected), Icons.payments_outlined, GinataColors.successSage),
                                _metric('Pending Balance', GinataFormatters.formatKES(pending), Icons.hourglass_bottom, GinataColors.warningOchre),
                                _metric('Total Expenses', GinataFormatters.formatKES(expenses), Icons.receipt_long, GinataColors.alertTerracotta),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: GinataColors.surfaceSubduedOf(context), borderRadius: BorderRadius.circular(12)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Collection progress', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: GinataColors.textPrimaryOf(context))),
                                      Text('${(collectionRate * 100).toStringAsFixed(0)}%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: GinataColors.successSage)),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(value: collectionRate, minHeight: 9, backgroundColor: GinataColors.outlineVariantOf(context).withValues(alpha: 0.4), color: GinataColors.successSage),
                                  ),
                                  const SizedBox(height: 6),
                                  Text('${GinataFormatters.formatKES(collected)} collected of ${GinataFormatters.formatKES(gross)} booked', style: TextStyle(fontSize: 10, color: GinataColors.textSecondaryOf(context))),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text('BOOKING ACTIVITY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.1, color: GinataColors.textSecondaryOf(context))),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: _metric('Total Bookings', '$_bookings', Icons.book_online, const Color(0xFF1D4ED8))),
                                const SizedBox(width: 10),
                                Expanded(child: _metric('Active', '$_activeBookings', Icons.event_available, GinataColors.successSage)),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: _metric('Nights Booked', '$_totalNights', Icons.nightlight_round, GinataColors.secondary)),
                                const SizedBox(width: 10),
                                Expanded(child: _metric('Avg / Night', GinataFormatters.formatKES(avgNightly), Icons.bedroom_parent, GinataColors.brassGold, sub: 'realized rate')),
                              ],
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
}

// ==========================================
// HOST TOOL 3 — PROPERTY EXPENSE LOG
// ==========================================
class PropertyExpensesDialog extends StatefulWidget {
  final dynamic property;
  const PropertyExpensesDialog({required this.property, super.key});

  @override
  State<PropertyExpensesDialog> createState() => PropertyExpensesDialogState();
}

class PropertyExpensesDialogState extends State<PropertyExpensesDialog> {
  bool _loading = true;
  bool _showForm = false;
  bool _saving = false;
  List<dynamic> _expenses = [];

  final _titleCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _vendorCtrl = TextEditingController();
  String _category = 'maintenance';
  String _method = 'mpesa';

  static const _categories = {
    'maintenance': 'Maintenance',
    'cleaning': 'Cleaning',
    'utilities': 'Utilities',
    'supplies': 'Supplies',
    'repairs': 'Repairs',
    'marketing': 'Marketing',
    'other': 'Other',
  };
  static const _methods = {'mpesa': 'M-Pesa', 'cash': 'Cash', 'bank': 'Bank Transfer', 'card': 'Card'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _vendorCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final exp = await ApiService.fetchExpenses(propertyId: widget.property['id'].toString());
      if (mounted) setState(() { _expenses = exp; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (title.isEmpty || amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a title and a valid amount.'), backgroundColor: GinataColors.alertTerracotta));
      return;
    }
    setState(() => _saving = true);
    try {
      await ApiService.createExpense({
        'property_id': widget.property['id'].toString(),
        'title': title,
        'category': _category,
        'amount': amount,
        'currency': 'KES',
        'expense_date': DateTime.now().toIso8601String().substring(0, 10),
        'vendor_name': _vendorCtrl.text.trim().isEmpty ? null : _vendorCtrl.text.trim(),
        'payment_method': _method,
      });
      _titleCtrl.clear();
      _amountCtrl.clear();
      _vendorCtrl.clear();
      if (mounted) setState(() { _showForm = false; _saving = false; });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Expense recorded.'), backgroundColor: GinataColors.successSage));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: GinataColors.alertTerracotta));
      }
    }
  }

  Future<void> _delete(String id) async {
    try {
      await ApiService.deleteExpense(id);
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _expenses.fold<double>(0.0, (sum, e) => sum + (double.tryParse(e['amount']?.toString() ?? '0') ?? 0.0));
    final df = DateFormat('dd MMM yyyy');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 580, maxHeight: MediaQuery.of(context).size.height * 0.88),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: GinataColors.warningOchre.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.receipt_long, color: GinataColors.warningOchre, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Property Expenses', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        Text(widget.property['name']?.toString() ?? 'Property', style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)), overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(color: GinataColors.warningOchre.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('TOTAL SPENT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, letterSpacing: 1, color: GinataColors.warningOchre)),
                          const SizedBox(height: 3),
                          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(GinataFormatters.formatKES(total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: GinataColors.warningOchre))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _showForm ? Colors.grey : GinataColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(_showForm ? Icons.close : Icons.add, size: 16),
                    label: Text(_showForm ? 'Cancel' : 'Add', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => setState(() => _showForm = !_showForm),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_showForm) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: GinataColors.surfaceSubduedOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.5))),
                          child: Column(
                            children: [
                              TextField(controller: _titleCtrl, decoration: const InputDecoration(labelText: 'Expense title *', hintText: 'e.g. Plumbing repair, cleaning crew')),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: _amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (KES) *', prefixText: 'KES '))),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _category,
                                      isExpanded: true,
                                      decoration: const InputDecoration(labelText: 'Category'),
                                      items: _categories.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis))).toList(),
                                      onChanged: (v) => setState(() => _category = v ?? _category),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(child: TextField(controller: _vendorCtrl, decoration: const InputDecoration(labelText: 'Vendor / Payee', hintText: 'Optional'))),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: _method,
                                      isExpanded: true,
                                      decoration: const InputDecoration(labelText: 'Paid via'),
                                      items: _methods.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value, style: const TextStyle(fontSize: 12)))).toList(),
                                      onChanged: (v) => setState(() => _method = v ?? _method),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: GinataColors.primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 13)),
                                  onPressed: _saving ? null : _save,
                                  child: _saving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Record Expense', style: TextStyle(fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _loading
                          ? Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator(color: GinataColors.primaryOf(context))))
                          : _expenses.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                      children: [
                                        Icon(Icons.receipt_long_outlined, size: 42, color: Colors.grey.shade400),
                                        const SizedBox(height: 8),
                                        Text('No expenses logged', style: TextStyle(fontWeight: FontWeight.bold, color: GinataColors.textPrimaryOf(context))),
                                        const SizedBox(height: 4),
                                        Text('Track maintenance, cleaning and utilities to see true net profit.', style: TextStyle(fontSize: 12, color: GinataColors.textSecondaryOf(context)), textAlign: TextAlign.center),
                                      ],
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _expenses.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                                  itemBuilder: (_, i) {
                                    final e = _expenses[i];
                                    final cat = (e['category'] ?? 'other').toString();
                                    final catLabel = _categories[cat] ?? cat;
                                    final date = DateTime.tryParse(e['expense_date']?.toString() ?? '');
                                    return Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(color: GinataColors.surfaceOf(context), borderRadius: BorderRadius.circular(12), border: Border.all(color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.5))),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(e['title']?.toString() ?? 'Expense', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), overflow: TextOverflow.ellipsis),
                                                const SizedBox(height: 3),
                                                Text('$catLabel • ${date != null ? df.format(date) : ''}${e['vendor_name'] != null && e['vendor_name'].toString().isNotEmpty ? " • ${e['vendor_name']}" : ""}', style: TextStyle(fontSize: 10, color: GinataColors.textSecondaryOf(context)), overflow: TextOverflow.ellipsis),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(GinataFormatters.formatKES(e['amount']), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: GinataColors.alertTerracotta)),
                                          IconButton(icon: const Icon(Icons.delete_outline, size: 18, color: Colors.grey), onPressed: () => _delete(e['id'].toString()), tooltip: 'Remove'),
                                        ],
                                      ),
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
}