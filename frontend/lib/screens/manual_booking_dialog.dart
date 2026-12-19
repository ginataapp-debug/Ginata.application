import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/ginata_theme.dart';
import '../services/api_service.dart';
import '../services/bookable_homes.dart';

class ManualBookingDialog extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const ManualBookingDialog({super.key, this.initialData});

  @override
  State<ManualBookingDialog> createState() => _ManualBookingDialogState();
}

class _ManualBookingDialogState extends State<ManualBookingDialog> {
  final _formKey = GlobalKey<FormState>();

  List<dynamic> _properties = [];

  String? _selectedPropertyId;
  String? _selectedUnitId;
  String _bookingSource = 'direct';
  String _reservationStatus = 'confirmed';

  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _guestsCtrl = TextEditingController(text: '2');

  DateTime _checkIn = DateTime.now().add(const Duration(days: 3));
  DateTime _checkOut = DateTime.now().add(const Duration(days: 7));
  final _checkInTimeCtrl = TextEditingController(text: '15:00');
  final _checkOutTimeCtrl = TextEditingController(text: '11:00');

  final _nightlyRateCtrl = TextEditingController(text: '');
  final _cleaningFeeCtrl = TextEditingController(text: '0');
  final _serviceFeeCtrl = TextEditingController(text: '0');
  final _discountCtrl = TextEditingController(text: '0');

  // Initial Deposit
  final bool _recordInitialPayment = false;
  final _depositAmountCtrl = TextEditingController(text: '50000');
  final String _paymentMethod = 'mpesa';
  final _txRefCtrl = TextEditingController();

  final _internalNotesCtrl = TextEditingController();
  final _specialRequestsCtrl = TextEditingController();

  // Agent referral tracking
  bool _hasAgent = false;
  final _agentNameCtrl = TextEditingController();
  final _agentPhoneCtrl = TextEditingController();
  final _agentCommissionPctCtrl = TextEditingController(text: '10');

  // Conflict state
  bool _hostBlocked = false;
  bool _hasConflict = false;
  String? _conflictMessage;
  String? _conflictCheckError;
  bool _isCheckingConflict = false;
  int _conflictCheckSequence = 0;
  bool _overrideConflict = false;
  final _overrideReasonCtrl = TextEditingController();
  bool _isSaving = false;
  bool get _canCorrectGuest =>
      widget.initialData?['primary_guest_id'] != null &&
      widget.initialData?['primary_guest'] is Map &&
      ['draft', 'confirmed'].contains(widget.initialData?['reservation_status']) &&
      (num.tryParse(widget.initialData?['amount_paid']?.toString() ?? '0') == 0) &&
      !['completed', 'needs_review'].contains(widget.initialData?['guest_info_status']);

  bool get _editing => widget.initialData?['id'] != null;
  bool _loading = true;
  String? _loadError;

  String? _moneyError(String? value, {bool required = false}) {
    final raw = value?.trim() ?? '';
    if (!required && raw.isEmpty) return null;
    final amount = double.tryParse(raw);
    if (amount == null || !amount.isFinite || amount < 0 || (required && amount == 0)) return 'Invalid amount';
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadProperties();
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _refCtrl.dispose();
    _guestsCtrl.dispose();
    _checkInTimeCtrl.dispose();
    _checkOutTimeCtrl.dispose();
    _nightlyRateCtrl.dispose();
    _cleaningFeeCtrl.dispose();
    _serviceFeeCtrl.dispose();
    _discountCtrl.dispose();
    _depositAmountCtrl.dispose();
    _txRefCtrl.dispose();
    _internalNotesCtrl.dispose();
    _specialRequestsCtrl.dispose();
    _agentNameCtrl.dispose();
    _agentPhoneCtrl.dispose();
    _agentCommissionPctCtrl.dispose();
    _overrideReasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProperties() async {
    if (!_loading) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    final List<dynamic> props;
    try {
      final homes = await ApiService.fetchProperties();
      props = _editing ? homes : bookableHomes(homes);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = 'Could not load properties. Check your connection and try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    _loading = false;
    final requested = widget.initialData?['property_id']?.toString();
    final unit = widget.initialData?['unit_id']?.toString();
    final match = props.where((p) => p['id']?.toString() == requested).firstOrNull;
    if ((_editing || requested != null) &&
        (match == null || (unit != null && !(match['units'] as List? ?? []).any((u) => u['id']?.toString() == unit)))) {
      setState(() => _loadError = 'This property or unit is no longer available. Close this window and check the calendar.');
      return;
    }
    setState(() {
      _properties = props;
      final isExistingReservation = widget.initialData != null && widget.initialData!['id'] != null;
      if (isExistingReservation) {
        final init = widget.initialData!;
        _selectedPropertyId = init['property_id']?.toString();
        _selectedUnitId = init['unit_id']?.toString();
        _bookingSource = init['booking_source'] ?? 'direct';
        _reservationStatus = init['reservation_status'] ?? 'confirmed';

        final guest = init['primary_guest'] ?? {};
        _firstNameCtrl.text = guest['first_name'] ?? '';
        _lastNameCtrl.text = guest['last_name'] ?? '';
        _emailCtrl.text = guest['email'] ?? '';
        _phoneCtrl.text = guest['phone'] ?? '';

        if (init['check_in_date'] != null) {
          _checkIn = DateTime.tryParse(init['check_in_date'].toString()) ?? _checkIn;
        }
        if (init['check_out_date'] != null) {
          _checkOut = DateTime.tryParse(init['check_out_date'].toString()) ?? _checkOut;
        }
        _checkInTimeCtrl.text = init['check_in_time'] ?? '15:00';
        _checkOutTimeCtrl.text = init['check_out_time'] ?? '11:00';

        _guestsCtrl.text = (init['number_of_guests'] ?? 2).toString();
        _nightlyRateCtrl.text = (init['nightly_rate'] ?? '').toString();
        _cleaningFeeCtrl.text = (init['cleaning_fee'] ?? 0).toString();
        _serviceFeeCtrl.text = (init['service_fee'] ?? 0).toString();
        _discountCtrl.text = (init['discount_amount'] ?? 0).toString();

        _refCtrl.text = init['booking_reference'] ?? '';
        _internalNotesCtrl.text = init['internal_notes'] ?? '';
        _specialRequestsCtrl.text = init['special_requests'] ?? '';

        _hasAgent = init['has_agent'] == true;
        _agentNameCtrl.text = init['agent_name'] ?? '';
        _agentPhoneCtrl.text = init['agent_phone'] ?? '';
        _agentCommissionPctCtrl.text = (init['agent_commission_percent'] ?? 10).toString();
      } else {
        // New booking (possibly pre-seeded with property/dates from calendar)
        if (widget.initialData != null && widget.initialData!['property_id'] != null) {
          _selectedPropertyId = widget.initialData!['property_id']?.toString();
        } else if (props.isNotEmpty) {
          _selectedPropertyId = props[0]['id']?.toString();
        }
        if (widget.initialData != null && widget.initialData!['check_in_date'] != null) {
          _checkIn = DateTime.tryParse(widget.initialData!['check_in_date'].toString()) ?? _checkIn;
        }
        if (widget.initialData != null && widget.initialData!['check_out_date'] != null) {
          _checkOut = DateTime.tryParse(widget.initialData!['check_out_date'].toString()) ?? _checkOut;
        }

        final targetProp = props
            .where((p) => p['id']?.toString() == _selectedPropertyId)
            .firstOrNull;
        if (targetProp != null) {
          _selectedPropertyId = targetProp['id']?.toString();
          final units = targetProp['units'] as List<dynamic>?;
          if (units != null && units.isNotEmpty) {
            final requested = widget.initialData?['unit_id']?.toString();
            _selectedUnitId = units.any((u)=>u['id'].toString()==requested) ? requested : units[0]['id']?.toString();
          }
          _nightlyRateCtrl.text = (targetProp['default_nightly_rate'] ?? '').toString();
          _cleaningFeeCtrl.text = (targetProp['cleaning_fee'] ?? 0).toString();
        }
      }
    });
    _checkConflictsRealtime();
  }

  void _onPropertySelected(String? propId) {
    if (propId == null) return;
    setState(() {
      _selectedPropertyId = propId;
      _resetConflictOverride();
      final prop = _properties.where((p) => p['id']?.toString() == propId).firstOrNull;
      if (prop != null) {
        final units = prop['units'] as List<dynamic>?;
        _selectedUnitId = (units != null && units.isNotEmpty) ? units[0]['id']?.toString() : null;
        _nightlyRateCtrl.text = prop['default_nightly_rate']?.toString() ?? '';
        _cleaningFeeCtrl.text = prop['cleaning_fee']?.toString() ?? '0';
      }
    });
    _checkConflictsRealtime();
  }

  int get _nights => DateTime.utc(
    _checkOut.year,
    _checkOut.month,
    _checkOut.day,
  ).difference(DateTime.utc(_checkIn.year, _checkIn.month, _checkIn.day)).inDays;

  double get _subtotal {
    final rate = double.tryParse(_nightlyRateCtrl.text) ?? 0;
    final cleaning = double.tryParse(_cleaningFeeCtrl.text) ?? 0;
    final service = double.tryParse(_serviceFeeCtrl.text) ?? 0;
    final disc = double.tryParse(_discountCtrl.text) ?? 0;
    return (rate * (_nights > 0 ? _nights : 1)) + cleaning + service - disc;
  }

  double get _tax => 0.0; // 0.00% VAT Direct Rate

  double get _grandTotal => _subtotal + _tax;

  double get _agentCommissionAmount {
    if (!_hasAgent) return 0.0;
    final pct = double.tryParse(_agentCommissionPctCtrl.text) ?? 0.0;
    return (_grandTotal * (pct / 100.0));
  }

  double get _netHostPayout => _grandTotal - _agentCommissionAmount;

  void _resetConflictOverride() {
    _hasConflict = false;
    _conflictMessage = null;
    _overrideConflict = false;
    _overrideReasonCtrl.clear();
  }

  Future<bool> _checkConflictsRealtime() async {
    final propertyId = _selectedPropertyId;
    if (propertyId == null) return false;
    final sequence = ++_conflictCheckSequence;
    if (mounted) {
      setState(() {
        _isCheckingConflict = true;
        _conflictCheckError = null;
      });
    }
    try {
      final conflict = await ApiService.checkConflicts({
        'property_id': propertyId,
        'check_in_date': DateFormat('yyyy-MM-dd').format(_checkIn),
        'check_out_date': DateFormat('yyyy-MM-dd').format(_checkOut),
        if (_selectedUnitId != null) 'unit_id': _selectedUnitId,
        if (widget.initialData?['id'] != null) 'exclude_reservation_id': widget.initialData!['id'],
      });
      if (mounted && sequence == _conflictCheckSequence) {
        setState(() {
          _hasConflict = conflict['has_conflict'] == true;
          _hostBlocked = (conflict['conflicts'] as List? ?? []).any((c) => c['reservation_status'] == 'blocked');
          if (_hostBlocked || !_hasConflict) {
            _overrideConflict = false;
            _overrideReasonCtrl.clear();
          }
          _conflictMessage = _hostBlocked
              ? 'Unblock these nights in Calendar or choose different dates.'
              : conflict['message'];
          _isCheckingConflict = false;
        });
        return true;
      }
      return false;
    } catch (error) {
      if (mounted && sequence == _conflictCheckSequence) {
        setState(() {
          _isCheckingConflict = false;
          _conflictCheckError = error.toString();
        });
      }
      return false;
    }
  }

  Future<void> _submitBooking() async {
    if (_isSaving || _loading || _loadError != null) return;
    if (!_formKey.currentState!.validate() || _nights < 1 || !_grandTotal.isFinite || _grandTotal < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _nights < 1
                ? 'Check-out must be after check-in.'
                : (!_grandTotal.isFinite || _grandTotal < 0)
                ? 'Check your prices and discount.'
                : 'Please check the highlighted booking fields.',
          ),
        ),
      );
      return;
    }
    if (_selectedPropertyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a property')));
      return;
    }

    if (!await _checkConflictsRealtime() || !mounted) return;

    if (_hostBlocked || !_formKey.currentState!.validate() || !_grandTotal.isFinite || _grandTotal < 0) return;
    if (_hasConflict && !_overrideConflict) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Calendar conflict! Check the authorized override box to proceed.'),
          backgroundColor: GinataColors.alertTerracotta,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final payload = <String, dynamic>{
        'property_id': _selectedPropertyId,
        'unit_id': _selectedUnitId,
        'guest_first_name': _firstNameCtrl.text.trim(),
        'guest_last_name': _lastNameCtrl.text.trim(),
        'guest_email': _emailCtrl.text.trim().isNotEmpty ? _emailCtrl.text.trim() : null,
        'guest_phone': _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null,
        'primary_guest': {
          'first_name': _firstNameCtrl.text.trim(),
          'last_name': _lastNameCtrl.text.trim(),
          'email': _emailCtrl.text.trim().isNotEmpty ? _emailCtrl.text.trim() : null,
          'phone': _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null,
        },
        'booking_source': _bookingSource,
        'booking_reference': _refCtrl.text.trim().isNotEmpty ? _refCtrl.text.trim() : null,
        'reservation_status': _reservationStatus,
        'check_in_date': DateFormat('yyyy-MM-dd').format(_checkIn),
        'check_out_date': DateFormat('yyyy-MM-dd').format(_checkOut),
        'check_in_time': _checkInTimeCtrl.text.trim(),
        'check_out_time': _checkOutTimeCtrl.text.trim(),
        'number_of_guests': int.tryParse(_guestsCtrl.text) ?? 2,
        'nightly_rate': double.parse(_nightlyRateCtrl.text),
        'cleaning_fee': double.tryParse(_cleaningFeeCtrl.text) ?? 0,
        'service_fee': double.tryParse(_serviceFeeCtrl.text) ?? 0,
        'discount_amount': double.tryParse(_discountCtrl.text) ?? 0,
        'currency': 'KES',
        'has_agent': _hasAgent,
        'agent_name': _hasAgent && _agentNameCtrl.text.trim().isNotEmpty ? _agentNameCtrl.text.trim() : null,
        'agent_phone': _hasAgent && _agentPhoneCtrl.text.trim().isNotEmpty ? _agentPhoneCtrl.text.trim() : null,
        'agent_commission_percent': _hasAgent ? (double.tryParse(_agentCommissionPctCtrl.text) ?? 10.0) : 0.0,
        'internal_notes': _internalNotesCtrl.text.trim().isNotEmpty ? _internalNotesCtrl.text.trim() : null,
        'special_requests': _specialRequestsCtrl.text.trim().isNotEmpty ? _specialRequestsCtrl.text.trim() : null,
        'override_conflict': _overrideConflict,
        'conflict_override_reason': _overrideConflict ? _overrideReasonCtrl.text.trim() : null,
      };

      if (_recordInitialPayment) {
        payload['initial_payment'] = {
          'amount': double.tryParse(_depositAmountCtrl.text) ?? 0,
          'payment_method': _paymentMethod,
          'transaction_reference': _txRefCtrl.text.trim().isNotEmpty ? _txRefCtrl.text.trim() : null,
          'notes': 'Initial deposit recorded during booking creation',
        };
      }

      if (widget.initialData != null && widget.initialData!['id'] != null) {
        if (_canCorrectGuest) {
          final guest = payload['primary_guest'] as Map;
          final original = widget.initialData!['primary_guest'] as Map;
          if (guest.keys.any((key) =>
              (guest[key] ?? '') != (original[key] ?? '').toString().trim())) {
            payload['guest_correction'] = {
              ...guest,
              'expected_guest_id': widget.initialData!['primary_guest_id'],
            };
          }
        }
        for (final key in [
          'property_id',
          'primary_guest',
          'guest_first_name',
          'guest_last_name',
          'guest_email',
          'guest_phone',
          'reservation_status',
          'currency',
        ]) {
          payload.remove(key);
        }
        final saved = await ApiService.updateReservation(widget.initialData!['id'].toString(), payload);
        if (payload.containsKey('guest_correction') &&
            (saved['primary_guest_id'] == null ||
             saved['primary_guest_id'] == widget.initialData!['primary_guest_id'])) {
          throw StateError('Guest correction was not confirmed. Reopen the reservation.');
        }
      } else {
        await ApiService.createReservation(payload);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: GinataColors.alertTerracotta));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentProp = _properties.where((p) => p['id']?.toString() == _selectedPropertyId).firstOrNull;
    final units = (currentProp?['units'] as List<dynamic>?) ?? [];
    final selectedUnit = units.firstWhere((unit) => unit['id']?.toString() == _selectedUnitId, orElse: () => null);
    final generatedUnit = units.firstWhere((unit) => unit['is_generated'] == true, orElse: () => null);
    final capacity = selectedUnit != null && selectedUnit['is_generated'] != true
        ? selectedUnit['max_guests']
        : currentProp?['max_guests'] ?? (selectedUnit ?? generatedUnit)?['max_guests'];
    final maxGuests = int.tryParse(capacity?.toString() ?? '');

    if (_loading || _loadError != null) {
      return AlertDialog(
        scrollable: true,
        content: Text(_loadError ?? 'Loading properties…'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          if (!_loading) TextButton(onPressed: _loadProperties, child: const Text('Retry')),
        ],
      );
    }
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: GinataColors.surfaceOf(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Apple-style Header with reliable close button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GINATA STAY',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.secondaryOf(context),
                            ),
                          ),
                          Text(
                            (widget.initialData != null && widget.initialData!['id'] != null)
                                ? 'Edit Reservation'
                                : 'New Booking',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 24, color: GinataColors.textSecondaryOf(context)),
                      tooltip: 'Close',
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                    ),
                  ],
                ),
                const Divider(height: 16, color: Color(0x15101828)),

                // Scrollable Form Body
                Expanded(
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    // Keep every field mounted so validation includes offscreen values.
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Property & Unit Selection
                          _buildSectionTitle('1. Estate & Accommodation'),
                          const SizedBox(height: 8),
                          if (_properties.isEmpty)
                            Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: GinataColors.secondaryContainer.withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: GinataColors.secondaryOf(context).withValues(alpha: 0.5)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline, size: 18, color: GinataColors.primaryOf(context)),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Add or activate a home in Homes before creating a booking.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: GinataColors.primaryOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          DropdownButtonFormField<String>(
                            key: ValueKey('prop_$_selectedPropertyId'),
                            initialValue: _selectedPropertyId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Select Property *'),
                            items: _properties.map<DropdownMenuItem<String>>((p) {
                              return DropdownMenuItem(
                                value: p['id'].toString(),
                                child: Text(p['name'].toString(), overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                            onChanged: _editing ? null : _onPropertySelected,
                            validator: (val) => val == null ? 'Select property' : null,
                          ),
                          if (units.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              key: ValueKey('unit_$_selectedUnitId'),
                              initialValue: _selectedUnitId,
                              isExpanded: true,
                              decoration: const InputDecoration(labelText: 'Unit / Suite'),
                              items: units.map<DropdownMenuItem<String>>((u) {
                                return DropdownMenuItem(value: u['id'].toString(), child: Text(u['name'].toString()));
                              }).toList(),
                              onChanged: (val) {
                                setState(() {
                                  _selectedUnitId = val;
                                  _resetConflictOverride();
                                });
                                _checkConflictsRealtime();
                              },
                            ),
                          ],
                          const SizedBox(height: 16),

                          // 2. Primary Guest
                          _buildSectionTitle('2. Guest Details'),
                          const SizedBox(height: 8),
                          if (_editing)
                            Text(_canCorrectGuest
                                ? 'Changing guest details replaces the check-in link. Share the new link after saving.'
                                : 'Guest details are read-only for this stay.'),
                          TextFormField(
                            controller: _firstNameCtrl,
                            readOnly: _editing && !_canCorrectGuest,
                            decoration: const InputDecoration(labelText: 'First Name *', hintText: 'Amina'),
                            validator: _editing && !_canCorrectGuest ? null : (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _lastNameCtrl,
                            readOnly: _editing && !_canCorrectGuest,
                            decoration: const InputDecoration(labelText: 'Last Name *', hintText: 'Kariuki'),
                            validator: _editing ? null : (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _phoneCtrl,
                            readOnly: _editing && !_canCorrectGuest,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(labelText: 'Phone Number', hintText: '+254 700 000 000'),
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _emailCtrl,
                            readOnly: _editing && !_canCorrectGuest,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(labelText: 'Email Address', hintText: 'guest@email.com'),
                          ),
                          const SizedBox(height: 16),

                          // 3. Stay Dates, Times & Guest Count
                          _buildSectionTitle('3. Stay Dates & Length of Stay'),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () async {
                              final range = await showDateRangePicker(
                                context: context,
                                firstDate: _checkIn.isBefore(DateTime.now().subtract(const Duration(days: 30)))
                                    ? _checkIn
                                    : DateTime.now().subtract(const Duration(days: 30)),
                                lastDate: _checkOut.isAfter(DateTime.now().add(const Duration(days: 730)))
                                    ? _checkOut
                                    : DateTime.now().add(const Duration(days: 730)),
                                initialDateRange: DateTimeRange(start: _checkIn, end: _checkOut),
                                initialEntryMode: DatePickerEntryMode.calendar,
                                helpText: 'SELECT STAY DATES',
                                saveText: 'APPLY DATES',
                                errorInvalidText: 'Check-out must be after check-in',
                                builder: (context, child) {
                                  return Theme(
                                    data: Theme.of(context).copyWith(
                                      colorScheme: ColorScheme.light(
                                        primary: GinataColors.primary,
                                        onPrimary: Colors.white,
                                        surface: Colors.white,
                                        onSurface: GinataColors.textPrimaryOf(context),
                                      ),
                                    ),
                                    child: child!,
                                  );
                                },
                              );
                              if (!context.mounted || range == null) return;
                              if (!range.end.isAfter(range.start)) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(const SnackBar(content: Text('Check-out must be after check-in.')));
                                return;
                              }
                              setState(() {
                                _checkIn = range.start;
                                _checkOut = range.end;
                                _resetConflictOverride();
                              });
                              _checkConflictsRealtime();
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: GinataColors.surfaceSubduedOf(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: GinataColors.primaryOf(context).withValues(alpha: 0.3)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.calendar_month,
                                              color: GinataColors.primaryOf(context),
                                              size: 16,
                                            ),
                                            SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                'Stay dates',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                  color: GinataColors.primaryOf(context),
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: GinataColors.primaryOf(context),
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          '$_nights ${_nights == 1 ? "Night" : "Nights"}',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: GinataColors.surfaceOf(context),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'CHECK-IN',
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
                                                  DateFormat('EEE, MMM d, yyyy').format(_checkIn),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: GinataColors.textPrimaryOf(context),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 6),
                                        child: Icon(
                                          Icons.arrow_forward,
                                          size: 14,
                                          color: GinataColors.secondaryOf(context),
                                        ),
                                      ),
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: GinataColors.surfaceOf(context),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: GinataColors.outlineVariantOf(context).withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'CHECK-OUT',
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
                                                  DateFormat('EEE, MMM d, yyyy').format(_checkOut),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: GinataColors.textPrimaryOf(context),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(Icons.date_range, size: 12, color: GinataColors.secondaryOf(context)),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          'Selected: ${DateFormat("MMM d").format(_checkIn)} – ${DateFormat("MMM d, yyyy").format(_checkOut)}',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: GinataColors.secondaryOf(context),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Tap to change',
                                        style: TextStyle(fontSize: 10, color: GinataColors.textMutedOf(context)),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _guestsCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText: maxGuests == null ? 'Guests *' : 'Guests (max $maxGuests) *',
                                  ),
                                  validator: (value) {
                                    final guests = int.tryParse(value ?? '');
                                    if (guests == null || guests < 1) {
                                      return 'Enter at least 1 guest';
                                    }
                                    if (maxGuests != null && guests > maxGuests) {
                                      return 'Maximum capacity is $maxGuests';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: _bookingSource,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'Channel'),
                                  items: [
                                    if (!const [
                                      'direct',
                                      'phone',
                                      'airbnb',
                                      'booking_com',
                                      'other',
                                    ].contains(_bookingSource))
                                      DropdownMenuItem(
                                        value: _bookingSource,
                                        child: Text(_bookingSource, overflow: TextOverflow.ellipsis),
                                      ),
                                    const DropdownMenuItem(
                                      value: 'direct',
                                      child: Text('Direct (Host)', overflow: TextOverflow.ellipsis),
                                    ),
                                    const DropdownMenuItem(
                                      value: 'phone',
                                      child: Text('Phone/Walk-in', overflow: TextOverflow.ellipsis),
                                    ),
                                    const DropdownMenuItem(
                                      value: 'airbnb',
                                      child: Text('Airbnb', overflow: TextOverflow.ellipsis),
                                    ),
                                    const DropdownMenuItem(
                                      value: 'booking_com',
                                      child: Text('Booking.com', overflow: TextOverflow.ellipsis),
                                    ),
                                    const DropdownMenuItem(
                                      value: 'other',
                                      child: Text('Other', overflow: TextOverflow.ellipsis),
                                    ),
                                  ],
                                  onChanged: (v) => setState(() => _bookingSource = v ?? 'direct'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          if (_isCheckingConflict) ...[
                            LinearProgressIndicator(color: GinataColors.primaryOf(context), minHeight: 2),
                            const SizedBox(height: 8),
                            Text(
                              'Checking reservation and channel availability…',
                              style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context)),
                            ),
                            const SizedBox(height: 12),
                          ] else if (_conflictCheckError != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: GinataColors.errorContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.cloud_off_outlined, size: 18, color: GinataColors.alertTerracotta),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Availability could not be verified: $_conflictCheckError',
                                      style: TextStyle(fontSize: 12, color: GinataColors.textPrimaryOf(context)),
                                    ),
                                  ),
                                  TextButton(onPressed: () => _checkConflictsRealtime(), child: const Text('Retry')),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                          ] else if (_selectedPropertyId != null && !_hasConflict) ...[
                            const Row(
                              children: [
                                Icon(Icons.check_circle_outline, size: 16, color: GinataColors.successSage),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Dates are clear for this property and unit.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: GinataColors.successSage,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],

                          // Conflict Warning Box
                          if (_hasConflict) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: GinataColors.errorContainer.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: GinataColors.alertTerracotta),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Row(
                                    children: [
                                      Icon(Icons.warning_amber_rounded, size: 18, color: GinataColors.alertTerracotta),
                                      SizedBox(width: 6),
                                      Text(
                                        'CALENDAR CONFLICT DETECTED',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: GinataColors.alertTerracotta,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _conflictMessage ?? 'Dates overlap with an existing confirmed stay.',
                                    style: TextStyle(fontSize: 12, color: GinataColors.textPrimaryOf(context)),
                                  ),
                                  const SizedBox(height: 8),
                                  if (!_hostBlocked)
                                    Material(
                                      type: MaterialType.transparency,
                                      child: CheckboxListTile(
                                        contentPadding: EdgeInsets.zero,
                                        controlAffinity: ListTileControlAffinity.leading,
                                        title: const Text(
                                          'Authorized Override Conflict',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                        ),
                                        value: _overrideConflict,
                                        activeColor: GinataColors.primary,
                                        onChanged: (v) => setState(() => _overrideConflict = v ?? false),
                                      ),
                                    ),
                                  if (_overrideConflict)
                                    TextFormField(
                                      controller: _overrideReasonCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Override Reason *',
                                        hintText: 'e.g. Upgraded unit with host approval',
                                      ),
                                      validator: (value) => value == null || value.trim().length < 3
                                          ? 'Enter a reason of at least 3 characters'
                                          : null,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // 4. Financial Calculations in KES
                          _buildSectionTitle('4. Pricing & Rates (KES)'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _nightlyRateCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Nightly Rate (KES) *', prefixText: 'KES '),
                            onChanged: (_) => setState(() {}),
                            validator: (v) => _moneyError(v, required: true),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: _cleaningFeeCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Cleaning Fee', prefixText: 'KES '),
                                  validator: _moneyError,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: _discountCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Discount', prefixText: 'KES '),
                                  validator: _moneyError,
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Apple-style Grand Total Summary Card
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: GinataColors.surfaceSubduedOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0x15101828)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '$_nights night${_nights > 1 ? 's' : ''} stay',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: GinataColors.textPrimaryOf(context),
                                        ),
                                      ),
                                      Text(
                                        '0.00% VAT · Direct Kenyan Rate',
                                        style: TextStyle(fontSize: 10, color: GinataColors.textSecondaryOf(context)),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _grandTotal.isFinite ? GinataFormatters.formatKES(_grandTotal) : 'Check amounts',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: GinataColors.primaryOf(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 5. Agent Referral
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: GinataColors.surfaceOf(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0x18101828)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Material(
                                  type: MaterialType.transparency,
                                  child: SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'Agent / Broker Referral',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      'Track commission payout automatically',
                                      style: TextStyle(fontSize: 11, color: GinataColors.textSecondaryOf(context)),
                                    ),
                                    value: _hasAgent,
                                    activeThumbColor: GinataColors.primary,
                                    onChanged: (val) => setState(() => _hasAgent = val),
                                  ),
                                ),
                                if (_hasAgent) ...[
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _agentNameCtrl,
                                    validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
                                    decoration: const InputDecoration(
                                      labelText: 'Agent Name *',
                                      hintText: 'e.g. John Kamau',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    controller: _agentCommissionPctCtrl,
                                    validator: (v) {
                                      final pct = double.tryParse(v ?? '');
                                      return pct == null || !pct.isFinite || pct < 0 || pct > 100
                                          ? 'Enter a percentage from 0 to 100'
                                          : null;
                                    },
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Commission Percentage (%)',
                                      suffixText: '%',
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.deepPurple.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Flexible(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'Commission: ${GinataFormatters.formatKES(_agentCommissionAmount)}',
                                              style: TextStyle(fontSize: 11, color: Colors.deepPurple.shade800),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              'Net Host: ${GinataFormatters.formatKES(_netHostPayout)}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.deepPurple.shade900,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // 6. Notes & Status
                          _buildSectionTitle('6. Status & Notes'),
                          const SizedBox(height: 8),
                          if (_editing)
                            Text('Status: ${_reservationStatus.replaceAll("_", " ")}')
                          else
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              initialValue: _reservationStatus,
                              decoration: const InputDecoration(labelText: 'Reservation Status'),
                              items: const [
                                DropdownMenuItem(value: 'confirmed', child: Text('Confirmed')),
                                DropdownMenuItem(value: 'draft', child: Text('Draft Hold')),
                              ],
                              onChanged: (v) => setState(() => _reservationStatus = v ?? 'confirmed'),
                            ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: _internalNotesCtrl,
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Host Notes / Lockbox Code',
                              hintText: 'Notes for cleaning and arrival rituals...',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 16, color: Color(0x15101828)),

                // Action Buttons
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),

                    ElevatedButton.icon(
                      icon: _isSaving
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.check, size: 16),
                      label: Text(
                        _isSaving
                            ? 'Saving...'
                            : _isCheckingConflict
                            ? 'Checking…'
                            : ((widget.initialData != null && widget.initialData!['id'] != null)
                                  ? 'Save Changes'
                                  : 'Confirm Booking'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      onPressed: _isSaving || _isCheckingConflict ? null : _submitBooking,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.5,
        color: GinataColors.primaryOf(context),
      ),
    );
  }
}
