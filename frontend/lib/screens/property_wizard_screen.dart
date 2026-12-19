import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';

/// Full-screen, 11-section property editor used for both creating and editing
/// a property. New properties keep selected photos in memory and upload them
/// immediately after the property itself has been created.
class PropertyWizardScreen extends StatefulWidget {
  final Map<String, dynamic>? property;
  final VoidCallback? onSaved;

  const PropertyWizardScreen({super.key, this.property, this.onSaved});

  @override
  State<PropertyWizardScreen> createState() => _PropertyWizardScreenState();
}

class _StagedImage {
  final Uint8List bytes;
  final String name;

  const _StagedImage({required this.bytes, required this.name});
}

class _PropertyWizardScreenState extends State<PropertyWizardScreen> {
  static const int _maxGalleryImages = 12;

  static const Map<String, String> _propertyTypes = {
    'villa': 'Villa',
    'apartment': 'Apartment',
    'townhouse': 'Townhouse',
    'cottage': 'Cottage',
    'bungalow': 'Bungalow',
    'penthouse': 'Penthouse',
    'studio': 'Studio',
    'guesthouse': 'Guesthouse',
    'hotel': 'Hotel',
    'other': 'Other',
  };

  static const Map<String, String> _statusOptions = {
    'active': 'Active',
    'inactive': 'Inactive',
    'maintenance': 'Maintenance',
    'archived': 'Archived',
  };

  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _amenitiesCtrl;
  late final TextEditingController _houseRulesCtrl;
  late final TextEditingController _bedroomsCtrl;
  late final TextEditingController _bathroomsCtrl;
  late final TextEditingController _maxGuestsCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _cleaningCtrl;
  late final TextEditingController _airbnbCtrl;
  late final TextEditingController _bookingCtrl;
  late final Listenable _formListenable;

  late String _propertyType;
  late String _status;
  late String _coverUrl;

  final List<String> _galleryUrls = [];
  final List<_StagedImage> _stagedImages = [];
  int? _stagedCoverIndex;

  bool _saving = false;
  bool _galleryBusy = false;
  String? _errorText;
  String? _statusMessage;
  int _uploadCurrent = 0;
  int _uploadTotal = 0;

  bool get _isEditing => widget.property != null;
  bool get _busy => _saving || _galleryBusy;
  String get _propertyId => _text(widget.property?['id']);
  String get _currency => _text(widget.property?['currency'], fallback: 'KES');

  @override
  void initState() {
    super.initState();
    final property = widget.property;

    _nameCtrl = TextEditingController(text: _text(property?['name']));
    _addressCtrl = TextEditingController(text: _text(property?['address']));
    _cityCtrl = TextEditingController(
      text: _text(property?['city'], fallback: _isEditing ? '' : 'Nairobi'),
    );
    _countryCtrl = TextEditingController(
      text: _text(property?['country'], fallback: 'Kenya'),
    );
    _descriptionCtrl = TextEditingController(
      text: _text(property?['description']),
    );
    _amenitiesCtrl = TextEditingController(
      text: _amenitiesText(property?['amenities']),
    );
    _houseRulesCtrl = TextEditingController(
      text: _text(property?['house_rules']),
    );
    _bedroomsCtrl = TextEditingController(
      text: _numberText(property?['bedrooms']),
    );
    _bathroomsCtrl = TextEditingController(
      text: _numberText(property?['bathrooms']),
    );
    _maxGuestsCtrl = TextEditingController(
      text: _numberText(property?['max_guests']),
    );
    _rateCtrl = TextEditingController(
      text: _numberText(property?['default_nightly_rate']),
    );
    _cleaningCtrl = TextEditingController(
      text: _numberText(property?['cleaning_fee']),
    );
    _airbnbCtrl = TextEditingController(
      text: _text(property?['airbnb_ical_url']),
    );
    _bookingCtrl = TextEditingController(
      text: _text(property?['booking_com_ical_url']),
    );

    final rawType = _text(property?['property_type']);
    _propertyType = _propertyTypes.containsKey(rawType) ? rawType : 'villa';
    final rawStatus = _text(property?['status']);
    _status = _statusOptions.containsKey(rawStatus) ? rawStatus : 'active';
    _coverUrl = _text(property?['image_url']);

    final rawGallery = property?['gallery_urls'];
    if (rawGallery is List) {
      for (final entry in rawGallery) {
        final url = _text(entry);
        if (url.isNotEmpty && !_galleryUrls.contains(url)) {
          _galleryUrls.add(url);
        }
      }
    }

    _formListenable = Listenable.merge([
      _nameCtrl,
      _addressCtrl,
      _cityCtrl,
      _countryCtrl,
      _descriptionCtrl,
      _amenitiesCtrl,
      _houseRulesCtrl,
      _bedroomsCtrl,
      _bathroomsCtrl,
      _maxGuestsCtrl,
      _rateCtrl,
      _cleaningCtrl,
      _airbnbCtrl,
      _bookingCtrl,
    ]);
  }

  @override
  void dispose() {
    for (final controller in [
      _nameCtrl,
      _addressCtrl,
      _cityCtrl,
      _countryCtrl,
      _descriptionCtrl,
      _amenitiesCtrl,
      _houseRulesCtrl,
      _bedroomsCtrl,
      _bathroomsCtrl,
      _maxGuestsCtrl,
      _rateCtrl,
      _cleaningCtrl,
      _airbnbCtrl,
      _bookingCtrl,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String _text(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;
    return value.toString().trim();
  }

  String _numberText(dynamic value) {
    if (value == null) return '';
    if (value is num) {
      if (value == value.roundToDouble()) return value.toInt().toString();
      return value.toString();
    }
    return value.toString().trim();
  }

  String _amenitiesText(dynamic value) {
    if (value is! List) return '';
    return value
        .map((entry) => _text(entry))
        .where((entry) => entry.isNotEmpty)
        .join(', ');
  }

  List<String> _extractUrls(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((entry) => _text(entry))
        .where((entry) => entry.isNotEmpty)
        .toList();
  }

  String _formatPrice(double amount) {
    if (_currency == 'KES') return GinataFormatters.formatKES(amount);
    return NumberFormat.currency(name: _currency, symbol: '$_currency ')
        .format(amount);
  }

  String _cleanError(Object error) {
    return error
        .toString()
        .replaceFirst(RegExp(r'^(Exception|ApiException):\s*'), '')
        .trim();
  }

  double? _parseDecimal(String raw) {
    final text = raw.replaceAll(',', '').trim();
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    return value != null && value.isFinite ? value : null;
  }

  int? _parseWholeNumber(String raw) {
    final text = raw.replaceAll(',', '').trim();
    if (text.isEmpty) return null;
    return int.tryParse(text);
  }

  List<String> _parseAmenities([String? raw]) {
    final source = raw ?? _amenitiesCtrl.text;
    final seen = <String>{};
    final amenities = <String>[];
    for (final part in source.split(',')) {
      final amenity = part.trim();
      if (amenity.isEmpty) continue;
      if (seen.add(amenity)) amenities.add(amenity);
    }
    return amenities;
  }

  String? _validateForm() {
    if (_nameCtrl.text.trim().isEmpty) {
      return 'Please provide a property name.';
    }
    if (!_isEditing && _addressCtrl.text.trim().isEmpty) {
      return 'Please provide the property address.';
    }
    if (!_isEditing && _cityCtrl.text.trim().isEmpty) {
      return 'Please provide the city or location.';
    }

    final rate = _parseDecimal(_rateCtrl.text);
    if (rate == null || rate <= 0) {
      return 'Nightly rate must be greater than zero.';
    }

    final bedroomsText = _bedroomsCtrl.text.trim();
    final bedrooms = _parseWholeNumber(bedroomsText);
    if (bedroomsText.isNotEmpty && (bedrooms == null || bedrooms < 0)) {
      return 'Bedrooms must be zero or a positive whole number.';
    }

    final bathroomsText = _bathroomsCtrl.text.trim();
    final bathrooms = _parseWholeNumber(bathroomsText);
    if (bathroomsText.isNotEmpty && (bathrooms == null || bathrooms < 0)) {
      return 'Bathrooms must be zero or a positive whole number.';
    }

    final guestsText = _maxGuestsCtrl.text.trim();
    final guests = _parseWholeNumber(guestsText);
    if (guestsText.isNotEmpty && (guests == null || guests < 1)) {
      return 'Maximum guests must be at least one.';
    }

    final cleaningText = _cleaningCtrl.text.trim();
    final cleaning = _parseDecimal(cleaningText);
    if (cleaningText.isNotEmpty && (cleaning == null || cleaning < 0)) {
      return 'Cleaning fee must be zero or a positive number.';
    }

    if (_parseAmenities().length > 50) {
      return 'Enter no more than 50 amenities.';
    }

    if (_isEditing && _propertyId.isEmpty) {
      return 'This property could not be identified. Close the editor and try again.';
    }

    return null;
  }

  Map<String, dynamic> _buildPayload() {
    final address = _addressCtrl.text.trim();
    final city = _cityCtrl.text.trim();
    final rate = _parseDecimal(_rateCtrl.text) ?? 0;
    final cleaning = _parseDecimal(_cleaningCtrl.text) ?? 0;
    final description = _descriptionCtrl.text.trim();
    final houseRules = _houseRulesCtrl.text.trim();
    final airbnb = _airbnbCtrl.text.trim();
    final booking = _bookingCtrl.text.trim();

    return {
      'name': _nameCtrl.text.trim(),
      if (!_isEditing || address != _text(widget.property?['address']))
        'address': address.isEmpty ? null : address,
      if (!_isEditing || city != _text(widget.property?['city']))
        'city': city.isEmpty ? null : city,
      'country': _countryCtrl.text.trim(),
      'property_type': _propertyType,
      'status': _status,
      'description': description.isEmpty ? null : description,
      'amenities': _parseAmenities(),
      'bedrooms': _parseWholeNumber(_bedroomsCtrl.text),
      'bathrooms': _parseWholeNumber(_bathroomsCtrl.text),
      'max_guests': _parseWholeNumber(_maxGuestsCtrl.text),
      'default_nightly_rate': rate,
      'cleaning_fee': cleaning,
      if (airbnb != _text(widget.property?['airbnb_ical_url']))
        'airbnb_ical_url': airbnb.isEmpty ? null : airbnb,
      if (booking != _text(widget.property?['booking_com_ical_url']))
        'booking_com_ical_url': booking.isEmpty ? null : booking,
      'house_rules': houseRules.isEmpty ? null : houseRules,
    };
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();

    final validationError = _validateForm();
    if (validationError != null) {
      setState(() => _errorText = validationError);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final editing = _isEditing;

    setState(() {
      _saving = true;
      _errorText = null;
      _statusMessage = editing ? 'Saving changes...' : 'Creating property...';
      _uploadCurrent = 0;
      _uploadTotal = 0;
    });

    try {
      final payload = _buildPayload();
      if (editing) {
        await ApiService.updateProperty(_propertyId, payload);
        widget.onSaved?.call();
        if (!mounted) return;
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Property updated successfully.'),
            backgroundColor: GinataColors.successSage,
          ),
        );
        Navigator.of(context).pop(true);
        return;
      }

      final created = await ApiService.createProperty(payload);
      final newPropertyId = _extractPropertyId(created);
      String? galleryWarning;
      if (_stagedImages.isNotEmpty) {
        if (newPropertyId == null) {
          galleryWarning =
              'The server did not return the new property id, so the selected photos were not uploaded.';
        } else {
          galleryWarning = await _uploadStagedGallery(newPropertyId);
        }
      }

      widget.onSaved?.call();
      if (!mounted) return;

      if (galleryWarning != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Property created. $galleryWarning'),
            backgroundColor: GinataColors.warningOchre,
            duration: const Duration(seconds: 6),
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              _stagedImages.isEmpty
                  ? 'Property created successfully.'
                  : 'Property created with ${_stagedImages.length} photo(s).',
            ),
            backgroundColor: GinataColors.successSage,
          ),
        );
      }
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _statusMessage = null;
        _uploadCurrent = 0;
        _uploadTotal = 0;
        _errorText = _cleanError(error);
      });
    }
  }

  String? _extractPropertyId(Map<String, dynamic> response) {
    // Backend returns {'id': '<uuid-string>', ...} from FastAPI with SQLAlchemy
    final id = _text(response['id']);
    if (id.isNotEmpty) return id;

    // Fallback to nested property.id for compatibility
    final nested = response['property'];
    if (nested is Map) {
      final nestedId = _text(nested['id']);
      if (nestedId.isNotEmpty) return nestedId;
    }
    return null;
  }

  /// Uploads staged photos after a new property has been created. The chosen
  /// cover is uploaded first so the backend makes it the property cover. A
  /// failure never invalidates the property itself; the caller gets a warning.
  Future<String?> _uploadStagedGallery(String propertyId) async {
    final ordered = List<_StagedImage>.from(_stagedImages);
    final coverIndex = _stagedCoverIndex;
    if (coverIndex != null && coverIndex >= 0 && coverIndex < ordered.length) {
      final cover = ordered.removeAt(coverIndex);
      ordered.insert(0, cover);
    }

    final uploadedUrls = <String>[];
    var failures = 0;
    String? firstError;
    String? serverCover;

    for (var index = 0; index < ordered.length; index++) {
      if (!mounted) break;
      setState(() {
        _uploadCurrent = index + 1;
        _uploadTotal = ordered.length;
        _statusMessage = 'Uploading photo ${index + 1} of ${ordered.length}...';
      });
      try {
        final result = await ApiService.uploadPropertyGalleryImage(
          propertyId,
          ordered[index].bytes,
          ordered[index].name,
        );
        final urls = _extractUrls(result['gallery_urls']);
        final cover = _text(result['cover_url']);
        uploadedUrls
          ..clear()
          ..addAll(urls);
        if (cover.isNotEmpty) serverCover = cover;
        if (!mounted) break;
        setState(() {
          _galleryUrls
            ..clear()
            ..addAll(urls);
          if (cover.isNotEmpty) _coverUrl = cover;
        });
      } catch (error) {
        failures++;
        firstError ??= _cleanError(error);
      }
    }

    String? coverWarning;
    if (uploadedUrls.isNotEmpty && mounted) {
      final coverToApply = serverCover?.isNotEmpty == true
          ? serverCover
          : uploadedUrls.first;
      if (coverToApply != null) {
        try {
          await ApiService.updateProperty(propertyId, {
            'image_url': coverToApply,
          });
          if (mounted) setState(() => _coverUrl = coverToApply);
        } catch (_) {
          coverWarning = 'The cover photo could not be applied.';
        }
      }
    }

    if (!mounted) return null;
    setState(() {
      _statusMessage = null;
      _uploadCurrent = 0;
      _uploadTotal = 0;
    });

    if (failures > 0) {
      final detail = firstError == null ? '' : ' $firstError';
      return '$failures of ${ordered.length} photo(s) could not be uploaded.$detail';
    }
    return coverWarning;
  }

  Future<void> _addGalleryPhotos() async {
    if (_busy) return;
    if (_isEditing) {
      await _uploadGalleryPhotosNow();
    } else {
      await _stageGalleryPhotos();
    }
  }

  Future<void> _stageGalleryPhotos() async {
    final slots = _maxGalleryImages - _stagedImages.length;
    if (slots <= 0) {
      setState(() {
        _errorText = 'You can add up to $_maxGalleryImages gallery photos.';
      });
      return;
    }

    setState(() {
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Choose photos from your device...';
    });

    try {
      final pickedFiles = await FilePicker.pickFiles(type: FileType.image);
      if (!mounted) return;
      if (pickedFiles.isEmpty) {
        setState(() {
          _galleryBusy = false;
          _statusMessage = null;
        });
        return;
      }

      final selected = pickedFiles.take(slots).toList();
      final staged = <_StagedImage>[];
      for (final picked in selected) {
        final bytes = await picked.readAsBytes();
        staged.add(_StagedImage(bytes: bytes, name: picked.name));
      }

      if (!mounted) return;
      setState(() {
        _stagedImages.addAll(staged);
        _stagedCoverIndex ??= _stagedImages.isEmpty ? null : 0;
        _galleryBusy = false;
        _statusMessage = null;
        if (pickedFiles.length > slots) {
          _errorText =
              'Only $slots more photo(s) were added (maximum $_maxGalleryImages).';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        _errorText =
            'Could not read the selected photos: ${_cleanError(error)}';
      });
    }
  }

  Future<void> _uploadGalleryPhotosNow() async {
    final slots = _maxGalleryImages - _galleryUrls.length;
    if (slots <= 0) {
      setState(() {
        _errorText =
            'This property already has $_maxGalleryImages gallery photos.';
      });
      return;
    }

    setState(() {
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Choose photos from your device...';
    });

    try {
      final pickedFiles = await FilePicker.pickFiles(type: FileType.image);
      if (!mounted) return;
      if (pickedFiles.isEmpty) {
        setState(() {
          _galleryBusy = false;
          _statusMessage = null;
        });
        return;
      }

      final selected = pickedFiles.take(slots).toList();
      for (var index = 0; index < selected.length; index++) {
        final picked = selected[index];
        final bytes = await picked.readAsBytes();
        final result = await ApiService.uploadPropertyGalleryImage(
          _propertyId,
          bytes,
          picked.name,
        );
        final urls = _extractUrls(result['gallery_urls']);
        final cover = _text(result['cover_url']);
        if (!mounted) return;
        setState(() {
          _galleryUrls
            ..clear()
            ..addAll(urls);
          if (cover.isNotEmpty) _coverUrl = cover;
          _statusMessage =
              'Uploading photos ${index + 1} of ${selected.length}...';
        });
      }

      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        if (pickedFiles.length > slots) {
          _errorText =
              'Only $slots photo(s) were uploaded (maximum $_maxGalleryImages).';
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${selected.length} photo(s) uploaded.'),
          backgroundColor: GinataColors.successSage,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        _errorText =
            'Could not upload the selected photos: ${_cleanError(error)}';
      });
    }
  }

  Future<void> _uploadCoverPhoto() async {
    if (_busy) return;

    setState(() {
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Choose a cover photo...';
    });

    try {
      final picked = await FilePicker.pickFile(type: FileType.image);
      if (!mounted) return;
      if (picked == null) {
        setState(() {
          _galleryBusy = false;
          _statusMessage = null;
        });
        return;
      }

      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() => _statusMessage = 'Uploading cover photo...');

      final url = await ApiService.uploadImage(bytes, picked.name);
      await ApiService.updateProperty(_propertyId, {'image_url': url});
      if (!mounted) return;
      setState(() {
        _coverUrl = url;
        _galleryBusy = false;
        _statusMessage = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cover photo updated.'),
          backgroundColor: GinataColors.successSage,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        _errorText = 'Could not upload the cover photo: ${_cleanError(error)}';
      });
    }
  }

  Future<void> _removeGalleryImage(String url) async {
    if (_busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Remove this photo?'),
        content: const Text(
          'The photo is removed from this property. If it was uploaded by '
          'your organisation it is also deleted from storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: GinataColors.alertTerracotta,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove photo'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Removing photo...';
    });

    try {
      final result = await ApiService.deletePropertyGalleryImage(
        _propertyId,
        url,
      );
      final urls = _extractUrls(result['gallery_urls']);
      final cover = _text(result['cover_url']);
      if (!mounted) return;
      setState(() {
        _galleryUrls
          ..clear()
          ..addAll(urls);
        _coverUrl = cover;
        _galleryBusy = false;
        _statusMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        _errorText = 'Could not remove the photo: ${_cleanError(error)}';
      });
    }
  }

  Future<void> _setGalleryCover(String url) async {
    if (_busy || _coverUrl == url) return;

    setState(() {
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Applying cover photo...';
    });

    try {
      final result = await ApiService.setPropertyCoverImage(_propertyId, url);
      final cover = _text(result['cover_url']);
      if (!mounted) return;
      setState(() {
        _coverUrl = cover.isEmpty ? url : cover;
        _galleryBusy = false;
        _statusMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryBusy = false;
        _statusMessage = null;
        _errorText = 'Could not set the cover photo: ${_cleanError(error)}';
      });
    }
  }

  Future<void> _moveGalleryImage(int index, int delta) async {
    if (_busy) return;
    final target = index + delta;
    if (target < 0 || target >= _galleryUrls.length) return;

    final previous = List<String>.from(_galleryUrls);
    setState(() {
      final item = _galleryUrls.removeAt(index);
      _galleryUrls.insert(target, item);
      _galleryBusy = true;
      _errorText = null;
      _statusMessage = 'Saving photo order...';
    });

    try {
      final result = await ApiService.reorderPropertyGallery(
        _propertyId,
        List<String>.from(_galleryUrls),
      );
      final urls = _extractUrls(result['gallery_urls']);
      if (!mounted) return;
      setState(() {
        _galleryUrls
          ..clear()
          ..addAll(urls);
        _galleryBusy = false;
        _statusMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _galleryUrls
          ..clear()
          ..addAll(previous);
        _galleryBusy = false;
        _statusMessage = null;
        _errorText = 'Could not reorder the photos: ${_cleanError(error)}';
      });
    }
  }

  void _setStagedCover(int index) {
    if (_busy || index < 0 || index >= _stagedImages.length) return;
    setState(() => _stagedCoverIndex = index);
  }

  void _removeStagedImage(int index) {
    if (_busy || index < 0 || index >= _stagedImages.length) return;
    setState(() {
      _stagedImages.removeAt(index);
      if (_stagedImages.isEmpty) {
        _stagedCoverIndex = null;
      } else if (_stagedCoverIndex == null || _stagedCoverIndex == index) {
        _stagedCoverIndex = 0;
      } else if (_stagedCoverIndex! > index) {
        _stagedCoverIndex = _stagedCoverIndex! - 1;
      }
    });
  }

  void _clearStagedImages() {
    if (_busy) return;
    setState(() {
      _stagedImages.clear();
      _stagedCoverIndex = null;
    });
  }

  void _cancel() {
    if (_busy) return;
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final sections = _buildSections();
    final leftSections = sections.take(6).toList();
    final rightSections = sections.skip(6).toList();

    final content = isWide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: _withGaps(leftSections, const SizedBox(height: 16)),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: _withGaps(
                    rightSections,
                    const SizedBox(height: 16),
                  ),
                ),
              ),
            ],
          )
        : Column(children: _withGaps(sections, const SizedBox(height: 14)));

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: GinataColors.backgroundOf(context),
        appBar: AppBar(
          backgroundColor: GinataColors.backgroundOf(context),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            icon: Icon(Icons.arrow_back, color: GinataColors.primaryOf(context)),
            onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          ),
          title: Text(
            _isEditing ? 'Edit Property' : 'Add Property',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: GinataColors.primaryOf(context),
            ),
          ),
        ),
        body: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: SizedBox(width: double.infinity, child: content),
            ),
          ),
        ),
        bottomNavigationBar: _buildBottomBar(context, isWide),
      ),
    );
  }

  List<Widget> _withGaps(List<Widget> children, Widget gap) {
    final result = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) result.add(gap);
      result.add(children[index]);
    }
    return result;
  }

  List<Widget> _buildSections() {
    return [
      _buildBasicSection(),
      _buildTypeSection(),
      _buildLocationSection(),
      _buildCapacitySection(),
      _buildDescriptionSection(),
      _buildAmenitiesSection(),
      _buildHouseRulesSection(),
      _buildPricingSection(),
      _buildGallerySection(),
      _buildChannelsSection(),
      _buildReviewSection(),
    ];
  }

  Widget _sectionCard({
    required int number,
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GinataColors.outlineVariantOf(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.035),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: GinataColors.primaryOf(context),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: GinataColors.primaryOf(context),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: GinataColors.textSecondaryOf(context),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 20, color: GinataColors.secondaryOf(context)),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _responsiveFieldRow({
    required List<Widget> children,
    double minWidthForRow = 380,
    double gap = 12,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < minWidthForRow) {
          final stacked = <Widget>[];
          for (var index = 0; index < children.length; index++) {
            if (index > 0) stacked.add(SizedBox(height: gap));
            stacked.add(children[index]);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: stacked,
          );
        }

        final rowChildren = <Widget>[];
        for (var index = 0; index < children.length; index++) {
          if (index > 0) rowChildren.add(SizedBox(width: gap));
          rowChildren.add(Expanded(child: children[index]));
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rowChildren,
        );
      },
    );
  }

  Widget _numberField(
    TextEditingController controller,
    String label, {
    String? hint,
  }) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Widget _noteBox(
    String message, {
    IconData icon = Icons.info_outline,
    bool warning = false,
  }) {
    final background = warning
        ? GinataColors.warningContainer.withValues(alpha: 0.65)
        : GinataColors.surfaceSubduedOf(context);
    final foreground = warning
        ? GinataColors.warningOchre
        : GinataColors.textSecondaryOf(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBasicSection() {
    return _sectionCard(
      number: 1,
      icon: Icons.home_work_outlined,
      title: 'Basic Information',
      subtitle:
          'Name the listing and choose whether it is available to guests.',
      children: [
        TextField(
          controller: _nameCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Property name *',
            hintText: 'e.g. Karen Forest Pavilion',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Listing status'),
          items: _statusOptions.entries
              .map(
                (entry) => DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) setState(() => _status = value);
          },
        ),
      ],
    );
  }

  Widget _buildTypeSection() {
    return _sectionCard(
      number: 2,
      icon: Icons.category_outlined,
      title: 'Property Type',
      subtitle: 'Pick the category that best describes this stay.',
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _propertyTypes.entries.map((entry) {
            final selected = _propertyType == entry.key;
            return ChoiceChip(
              label: Text(entry.value),
              selected: selected,
              showCheckmark: false,
              backgroundColor: GinataColors.surfaceOf(context),
              selectedColor: GinataColors.secondaryContainer,
              side: BorderSide(
                color: selected
                    ? GinataColors.primary
                    : GinataColors.outlineVariantOf(context),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected
                    ? GinataColors.primary
                    : GinataColors.textSecondaryOf(context),
              ),
              onSelected: (isSelected) {
                if (isSelected) setState(() => _propertyType = entry.key);
              },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildLocationSection() {
    return _sectionCard(
      number: 3,
      icon: Icons.location_on_outlined,
      title: 'Location & Address',
      subtitle: 'Guests use this to find the property and plan their stay.',
      children: [
        TextField(
          controller: _addressCtrl,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: _isEditing ? 'Physical address' : 'Physical address *',
            hintText: 'e.g. Mbagathi Ridge, Gate 4',
          ),
        ),
        const SizedBox(height: 12),
        _responsiveFieldRow(
          minWidthForRow: 320,
          children: [
            TextField(
              controller: _cityCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: _isEditing ? 'City / Location' : 'City / Location *',
                hintText: 'Nairobi',
              ),
            ),
            TextField(
              controller: _countryCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Country',
                hintText: 'Kenya',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCapacitySection() {
    return _sectionCard(
      number: 4,
      icon: Icons.groups_2_outlined,
      title: 'Capacity',
      subtitle: 'Tell guests how many people the property comfortably sleeps.',
      children: [
        _responsiveFieldRow(
          minWidthForRow: 460,
          children: [
            _numberField(_bedroomsCtrl, 'Bedrooms', hint: '2'),
            _numberField(_bathroomsCtrl, 'Bathrooms', hint: '2'),
            _numberField(_maxGuestsCtrl, 'Max guests', hint: '4'),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Leave a field blank if it does not apply. Maximum guests must be at least one when provided.',
          style: TextStyle(
            fontSize: 11,
            color: GinataColors.textMutedOf(context),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildDescriptionSection() {
    return _sectionCard(
      number: 5,
      icon: Icons.notes_outlined,
      title: 'Description',
      subtitle:
          'Share the story, views and details that make this place special.',
      children: [
        TextField(
          controller: _descriptionCtrl,
          minLines: 3,
          maxLines: 6,
          maxLength: 10000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Property description',
            hintText: 'What makes this place special?',
            alignLabelWithHint: true,
            counterText: '',
            helperText: 'Up to 10,000 characters.',
          ),
        ),
      ],
    );
  }

  Widget _buildAmenitiesSection() {
    return _sectionCard(
      number: 6,
      icon: Icons.checkroom_outlined,
      title: 'Amenities',
      subtitle: 'List the comforts and features guests can expect.',
      children: [
        TextField(
          controller: _amenitiesCtrl,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Amenities',
            hintText: 'Wi-Fi, Parking, Pool, Backup power',
            helperText: 'Separate with commas. Up to 50 amenities.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _amenitiesCtrl,
          builder: (context, value, _) {
            final amenities = _parseAmenities(value.text);
            if (amenities.isEmpty) {
              return Text(
                'No amenities added yet.',
                style: TextStyle(fontSize: 11.5, color: GinataColors.textMutedOf(context)),
              );
            }
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final amenity in amenities.take(12))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: GinataColors.secondaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      amenity,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: GinataColors.primaryOf(context),
                      ),
                    ),
                  ),
                if (amenities.length > 12)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '+${amenities.length - 12} more',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: GinataColors.textSecondaryOf(context),
                      ),
                    ),
                  ),
                if (amenities.length > 50)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      '${amenities.length} / 50 — too many',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: GinataColors.alertTerracotta,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildHouseRulesSection() {
    return _sectionCard(
      number: 7,
      icon: Icons.rule_outlined,
      title: 'House Rules',
      subtitle: 'Set expectations for check-in, quiet hours, pets and more.',
      children: [
        TextField(
          controller: _houseRulesCtrl,
          minLines: 3,
          maxLines: 6,
          maxLength: 10000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'House rules',
            hintText:
                'Check-in from 3 PM, no parties, quiet hours after 10 PM...',
            alignLabelWithHint: true,
            counterText: '',
            helperText:
                'Shown to guests before they book. Up to 10,000 characters.',
          ),
        ),
      ],
    );
  }

  Widget _buildPricingSection() {
    return _sectionCard(
      number: 8,
      icon: Icons.payments_outlined,
      title: 'Pricing',
      subtitle: 'Set the direct nightly rate and optional cleaning fee.',
      children: [
        _responsiveFieldRow(
          minWidthForRow: 360,
          children: [
            TextField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Nightly rate ($_currency) *',
                hintText: '15000',
                prefixText: '$_currency ',
              ),
            ),
            TextField(
              controller: _cleaningCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Cleaning fee ($_currency)',
                hintText: '3500',
                prefixText: '$_currency ',
              ),
            ),
          ],
        ),
        if (!_isEditing) ...[
          const SizedBox(height: 12),
          _noteBox(
            'Currency: KES (fixed) · 0% VAT on direct bookings.',
            icon: Icons.verified_outlined,
          ),
        ],
      ],
    );
  }

  Widget _buildGallerySection() {
    final totalCount = _galleryUrls.length + _stagedImages.length;
    final busy = _busy;

    return _sectionCard(
      number: 9,
      icon: Icons.photo_library_outlined,
      title: 'Photo Gallery',
      subtitle: _isEditing
          ? 'Upload, reorder or remove photos. Changes save immediately.'
          : 'Pick photos now — they upload automatically after the property is created.',
      children: [
        _buildCoverPreview(),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_isEditing)
              OutlinedButton.icon(
                onPressed: busy ? null : _uploadCoverPhoto,
                icon: _galleryBusy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.photo_camera_outlined, size: 16),
                label: const Text('Upload cover'),
              ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: GinataColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: busy ? null : _addGalleryPhotos,
              icon: _galleryBusy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined, size: 17),
              label: Text(
                _isEditing ? 'Add gallery photos' : 'Add photos',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (!_isEditing && _stagedImages.isNotEmpty)
              TextButton.icon(
                onPressed: busy ? null : _clearStagedImages,
                icon: const Icon(Icons.clear_all, size: 16),
                label: const Text('Clear all'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '$totalCount of $_maxGalleryImages photos selected.',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: GinataColors.textSecondaryOf(context),
          ),
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: 10),
          _buildProgressBanner(),
        ],
        const SizedBox(height: 12),
        if (_isEditing)
          _galleryUrls.isEmpty
              ? _emptyGalleryHint(
                  'No gallery photos yet. Add up to $_maxGalleryImages photos, '
                  'then choose a cover. Guests only see the photos you upload.',
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var index = 0; index < _galleryUrls.length; index++)
                      _buildNetworkPhotoTile(_galleryUrls[index], index),
                  ],
                )
        else
          _stagedImages.isEmpty
              ? _emptyGalleryHint(
                  'No photos selected yet. Add up to $_maxGalleryImages photos '
                  'from your device. They will be kept in memory until the '
                  'property is created.',
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var index = 0; index < _stagedImages.length; index++)
                      _buildStagedPhotoTile(_stagedImages[index], index),
                  ],
                ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline,
              size: 14,
              color: GinataColors.textMutedOf(context),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _isEditing
                    ? 'Cover changes, deletions and reordering are saved immediately.'
                    : 'Photos stay in memory until you create the property, then upload automatically with progress.',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.4,
                  color: GinataColors.textMutedOf(context),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCoverPreview() {
    Widget? image;
    if (!_isEditing) {
      final selectedIndex =
          _stagedCoverIndex != null &&
              _stagedCoverIndex! >= 0 &&
              _stagedCoverIndex! < _stagedImages.length
          ? _stagedCoverIndex
          : (_stagedImages.isNotEmpty ? 0 : null);
      if (selectedIndex != null) {
        image = Image.memory(
          _stagedImages[selectedIndex].bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        );
      }
    } else if (_coverUrl.isNotEmpty) {
      image = Image.network(
        ApiService.mediaUrl(_coverUrl),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: GinataColors.surfaceContainerOf(context),
          child: Center(
            child: Icon(
              Icons.broken_image_outlined,
              size: 30,
              color: GinataColors.textMutedOf(context),
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: AspectRatio(
        aspectRatio: image == null ? 1.5 : 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: GinataColors.surfaceSubduedOf(context),
              child:
                  image ??
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 32,
                          color: GinataColors.secondaryOf(context),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isEditing
                              ? 'No cover photo yet'
                              : 'Cover photo preview',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: GinataColors.textSecondaryOf(context),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEditing ? 'Choose a photo below.' : 'Add a photo below.',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: GinataColors.textMutedOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
            if (image != null)
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'COVER PHOTO',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBanner() {
    final progress = _uploadTotal > 0 ? _uploadCurrent / _uploadTotal : null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: GinataColors.secondaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: GinataColors.primaryOf(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _statusMessage ?? 'Working...',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: GinataColors.primaryOf(context),
                  ),
                ),
              ),
              if (_uploadTotal > 0)
                Text(
                  '$_uploadCurrent / $_uploadTotal',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: GinataColors.textSecondaryOf(context),
                  ),
                ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.clamp(0, 1),
                minHeight: 4,
                backgroundColor: GinataColors.surfaceContainerOf(context),
                color: GinataColors.primaryOf(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNetworkPhotoTile(String url, int index) {
    final isCover = _coverUrl == url;
    return SizedBox(
      width: 154,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 104,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    ApiService.mediaUrl(url),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: GinataColors.surfaceContainerOf(context),
                      child: Icon(
                        Icons.broken_image_outlined,
                        size: 22,
                        color: GinataColors.textMutedOf(context),
                      ),
                    ),
                  ),
                  if (isCover)
                    Positioned(top: 6, left: 6, child: _photoBadge('COVER')),
                ],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _miniIconButton(
                icon: Icons.chevron_left,
                tooltip: 'Move left',
                onPressed: index == 0
                    ? null
                    : () => _moveGalleryImage(index, -1),
              ),
              _miniIconButton(
                icon: Icons.star,
                tooltip: 'Use as cover',
                color: isCover
                    ? GinataColors.brassGold
                    : GinataColors.textMutedOf(context),
                onPressed: isCover ? null : () => _setGalleryCover(url),
              ),
              _miniIconButton(
                icon: Icons.chevron_right,
                tooltip: 'Move right',
                onPressed: index == _galleryUrls.length - 1
                    ? null
                    : () => _moveGalleryImage(index, 1),
              ),
              _miniIconButton(
                icon: Icons.delete_outline,
                tooltip: 'Remove photo',
                color: GinataColors.alertTerracotta,
                onPressed: () => _removeGalleryImage(url),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStagedPhotoTile(_StagedImage image, int index) {
    final isCover = _stagedCoverIndex == index;
    return SizedBox(
      width: 154,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              height: 104,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    image.bytes,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                  if (isCover)
                    Positioned(top: 6, left: 6, child: _photoBadge('COVER')),
                ],
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _miniIconButton(
                icon: Icons.star,
                tooltip: 'Use as cover',
                color: isCover
                    ? GinataColors.brassGold
                    : GinataColors.textMutedOf(context),
                onPressed: isCover ? null : () => _setStagedCover(index),
              ),
              const SizedBox(width: 8),
              _miniIconButton(
                icon: Icons.delete_outline,
                tooltip: 'Remove photo',
                color: GinataColors.alertTerracotta,
                onPressed: () => _removeStagedImage(index),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _photoBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: GinataColors.primaryOf(context),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.bold,
          color: Colors.white,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _miniIconButton({
    required IconData icon,
    required String tooltip,
    Color? color,
    VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: _busy ? null : onPressed,
      icon: Icon(icon, size: 17, color: color ?? GinataColors.textSecondaryOf(context)),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
    );
  }

  Widget _emptyGalleryHint(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GinataColors.surfaceSubduedOf(context),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.4,
          color: GinataColors.textSecondaryOf(context),
        ),
      ),
    );
  }

  Widget _buildChannelsSection() {
    return _sectionCard(
      number: 10,
      icon: Icons.sync_alt,
      title: 'Channel Calendars',
      subtitle:
          'Connect Airbnb and Booking.com iCal feeds to keep availability in sync.',
      children: [
        TextField(
          controller: _airbnbCtrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Airbnb iCal URL',
            hintText: 'https://www.airbnb.com/calendar/ical/...',
            prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bookingCtrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Booking.com iCal URL',
            hintText:
                'https://admin.booking.com/hotel/hoteladmin/ical.html?...',
            prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
          ),
        ),
        const SizedBox(height: 10),
        _noteBox(
          'Optional. Paste the export links from each channel to sync bookings automatically.',
          icon: Icons.link,
        ),
      ],
    );
  }

  Widget _buildReviewSection() {
    return ListenableBuilder(
      listenable: _formListenable,
      builder: (context, _) {
        final rate = _parseDecimal(_rateCtrl.text);
        final cleaning = _parseDecimal(_cleaningCtrl.text) ?? 0;
        final amenities = _parseAmenities();
        final galleryCount = _galleryUrls.length + _stagedImages.length;
        final channels = [
          if (_airbnbCtrl.text.trim().isNotEmpty) 'Airbnb',
          if (_bookingCtrl.text.trim().isNotEmpty) 'Booking.com',
        ];

        return _sectionCard(
          number: 11,
          icon: Icons.fact_check_outlined,
          title: 'Review & Finish',
          subtitle: 'Check the summary, then save your listing.',
          children: [
            _reviewRow(
              'Property',
              _nameCtrl.text.trim().isEmpty ? 'Not set' : _nameCtrl.text.trim(),
            ),
            _reviewRow('Type', _propertyTypes[_propertyType] ?? _propertyType),
            _reviewRow('Status', _statusOptions[_status] ?? _status),
            _reviewRow('Location', _locationSummary()),
            _reviewRow('Capacity', _capacitySummary()),
            _reviewRow(
              'Nightly rate',
              rate == null || rate <= 0
                  ? 'Not set'
                  : _formatPrice(rate),
            ),
            _reviewRow(
              'Cleaning fee',
              _formatPrice(cleaning),
            ),
            _reviewRow(
              'Amenities',
              '${amenities.length} added${amenities.length > 50 ? ' (max 50)' : ''}',
            ),
            _reviewRow(
              'House rules',
              _houseRulesCtrl.text.trim().isEmpty ? 'Not set' : 'Added',
            ),
            _reviewRow('Photos', '$galleryCount selected'),
            _reviewRow(
              'Channels',
              channels.isEmpty ? 'No iCal feeds' : channels.join(' + '),
            ),
            const SizedBox(height: 14),
            if (!_isEditing && _stagedImages.isNotEmpty) ...[
              _noteBox(
                '${_stagedImages.length} photo(s) will upload right after the property is created. '
                'If a photo upload fails, the property is kept and you will see a warning.',
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(width: double.infinity, child: _buildSaveButton()),
            const SizedBox(height: 6),
            Text(
              _isEditing
                  ? 'Saving updates this property immediately.'
                  : 'The property is created first; gallery photos upload immediately after.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                color: GinataColors.textMutedOf(context),
                height: 1.35,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _reviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: GinataColors.textSecondaryOf(context),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: GinataColors.textPrimaryOf(context),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _locationSummary() {
    final parts = [
      _addressCtrl.text.trim(),
      _cityCtrl.text.trim(),
      _countryCtrl.text.trim(),
    ].where((part) => part.isNotEmpty).toList();
    return parts.isEmpty ? 'Not set' : parts.join(', ');
  }

  String _capacitySummary() {
    final bedrooms = _bedroomsCtrl.text.trim();
    final bathrooms = _bathroomsCtrl.text.trim();
    final guests = _maxGuestsCtrl.text.trim();
    final parts = <String>[
      if (bedrooms.isNotEmpty) '$bedrooms bed${bedrooms == '1' ? '' : 's'}',
      if (bathrooms.isNotEmpty) '$bathrooms bath${bathrooms == '1' ? '' : 's'}',
      if (guests.isNotEmpty) 'up to $guests guest${guests == '1' ? '' : 's'}',
    ];
    return parts.isEmpty ? 'Not set' : parts.join(' · ');
  }

  Widget _buildSaveButton() {
    final label = _saving
        ? 'Saving...'
        : (_isEditing ? 'Save Changes' : 'Create Property');
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: GinataColors.primary,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      onPressed: _busy ? null : _save,
      icon: _saving
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.check_circle_outline, size: 18),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }

  Widget _buildBottomBar(BuildContext context, bool isWide) {
    return Container(
      decoration: BoxDecoration(
        color: GinataColors.surfaceOf(context),
        border: Border(top: BorderSide(color: GinataColors.outlineVariantOf(context))),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_errorText != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: GinataColors.errorContainer,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 16,
                            color: GinataColors.alertTerracotta,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _errorText!,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: GinataColors.alertTerracotta,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_saving) ...[
                    Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _statusMessage ?? 'Saving...',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: GinataColors.primaryOf(context),
                            ),
                          ),
                        ),
                        if (_uploadTotal > 0)
                          Text(
                            '$_uploadCurrent / $_uploadTotal',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: GinataColors.textSecondaryOf(context),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (isWide)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: _busy ? null : _cancel,
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(width: 190, child: _buildSaveButton()),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 13,
                              ),
                            ),
                            onPressed: _busy ? null : _cancel,
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(flex: 2, child: _buildSaveButton()),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
