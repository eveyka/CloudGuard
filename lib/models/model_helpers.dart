DateTime parseModelDate(dynamic val, {DateTime? fallback}) {
  if (val is DateTime) return val;
  if (val is String && val.isNotEmpty) {
    final parsed = DateTime.tryParse(val);
    if (parsed != null) return parsed;
  }
  if (val is int) {
    return DateTime.fromMillisecondsSinceEpoch(val);
  }
  return fallback ?? DateTime.now();
}

DateTime? parseNullableModelDate(dynamic val) {
  if (val == null) return null;
  if (val is DateTime) return val;
  if (val is String && val.isNotEmpty) return DateTime.tryParse(val);
  if (val is int) return DateTime.fromMillisecondsSinceEpoch(val);
  return null;
}
