// Older listings may omit status. Only an explicit active status is bookable
// when the API supplies one. Preserve existing bookings for historical edits.
List<Map<String, dynamic>> bookableHomes(Iterable<dynamic> properties) {
  bool active(dynamic item) => (item['status'] ?? 'active') == 'active';
  final result = <Map<String, dynamic>>[];
  for (final property in properties) {
    if (!active(property)) continue;
    final units = property['units'] as List? ?? const [];
    final available = units.where(active).toList();
    if (units.isNotEmpty && available.isEmpty) continue;
    result.add({
      ...Map<String, dynamic>.from(property),
      'units': available,
    });
  }
  return result;
}
