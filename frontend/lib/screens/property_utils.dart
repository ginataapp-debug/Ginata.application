import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../theme/ginata_theme.dart';

// ============================================================
// SHARED PROPERTY HELPERS
// ============================================================

const Map<String, String> kPropertyStatusLabels = {
  'active': 'Active',
  'inactive': 'Inactive',
  'maintenance': 'Maintenance',
  'archived': 'Archived',
};

const Map<String, String> kPropertyTypeLabels = {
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

extension PropertyStringFallback on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}

String propertyText(dynamic value) => value?.toString() ?? '';

Future<void> showPropertyShare(BuildContext context, Map<String, dynamic> property) async {
  try {
    final url = await ApiService.propertyShareLink(propertyText(property['id']));
    if (!context.mounted) return;
    final copy = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Share with guests'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('The listing shows your main photo, location and rates.'),
            const SizedBox(height: 8),
            SelectableText(url),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: const Text('Open listing'),
          ),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Copy link')),
        ],
      ),
    );
    if (copy != true || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Guest listing link copied.')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not share listing: $error')));
    }
  }
}

DateTime propertyDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime? propertyDate(dynamic value) {
  final raw = propertyText(value).trim();
  if (raw.isEmpty) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  return propertyDay(parsed);
}

String propertyIsoDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

Map<String, dynamic> propertyMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> propertyMapList(dynamic value) {
  if (value is! List) return const [];
  return value.map(propertyMap).where((item) => item.isNotEmpty).toList();
}

List<String> propertyGallery(Map<String, dynamic> property) {
  final urls = <String>[];
  void add(dynamic value) {
    final url = ApiService.mediaUrl(value);
    if (url.isNotEmpty && !urls.contains(url)) urls.add(url);
  }

  add(property['image_url']);
  final gallery = property['gallery_urls'];
  if (gallery is List) {
    for (final item in gallery) {
      add(item);
    }
  }
  return urls;
}

String propertyLocation(Map<String, dynamic> property) {
  final parts = [
    property['address'],
    property['city'],
    property['country'],
  ]
      .map(propertyText)
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  return parts.isEmpty ? 'Location not set' : parts.join(', ');
}

Color propertyStatusColor(String status) {
  switch (status) {
    case 'active':
      return GinataColors.successSage;
    case 'maintenance':
      return GinataColors.warningOchre;
    case 'archived':
      return GinataColors.textMuted;
    default:
      return GinataColors.alertTerracotta;
  }
}

bool propertyCoversDay(Map<String, dynamic> reservation, DateTime day) {
  final checkIn = propertyDate(reservation['check_in_date'] ?? reservation['start_date']);
  final checkOut = propertyDate(reservation['check_out_date'] ?? reservation['end_date']);
  if (checkIn == null || checkOut == null) return false;
  return !day.isBefore(checkIn) && day.isBefore(checkOut);
}

List<Map<String, dynamic>> propertyActiveReservations(dynamic reservations) {
  return propertyMapList(reservations)
      .where((res) => propertyText(res['reservation_status']) != 'cancelled')
      .toList();
}

String propertyGuestName(Map<String, dynamic> reservation) {
  final guest = propertyMap(reservation['primary_guest']);
  final full =
      '${propertyText(guest['first_name'])} ${propertyText(guest['last_name'])}'
          .trim();
  return full.isEmpty ? 'Direct guest' : full;
}

String propertySourceLabel(dynamic value) {
  switch (propertyText(value).toLowerCase()) {
    case 'airbnb':
      return 'Airbnb';
    case 'booking_com':
    case 'booking':
      return 'Booking.com';
    case 'direct':
      return 'Direct';
    case 'manual':
      return 'Manual';
    default:
      return propertyText(value).ifEmpty('Direct');
  }
}

bool propertyIsUpcoming(Map<String, dynamic> reservation) {
  final checkOut = propertyDate(reservation['check_out_date']);
  if (checkOut == null) return false;
  final today = propertyDay(DateTime.now());
  return !checkOut.isBefore(today) &&
      propertyText(reservation['reservation_status']) != 'cancelled';
}
