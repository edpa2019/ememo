/// Helpers for values that are persisted as JSON.
///
/// Instants are stored in UTC so that reminder moments stay unambiguous across
/// devices. Calendar-only values (due date, recurrence end date) are stored as
/// `yyyy-MM-dd` so moving between time zones does not shift the date.
String? encodeInstant(DateTime? value) => value?.toUtc().toIso8601String();

DateTime? decodeInstant(Object? value) {
  if (value is! String || value.isEmpty) return null;
  return DateTime.tryParse(value)?.toLocal();
}

DateTime dateOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime todayDate([DateTime? clock]) {
  final now = (clock ?? DateTime.now()).toLocal();
  return DateTime(now.year, now.month, now.day);
}

String? encodeDateOnly(DateTime? value) {
  if (value == null) return null;
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-$month-$day';
}

DateTime? decodeDateOnly(Object? value) {
  if (value is! String || value.isEmpty) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (match == null) return decodeInstant(value) ?? DateTime.tryParse(value);
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final day = int.parse(match.group(3)!);
  return DateTime(year, month, day);
}

bool isSameCalendarDay(DateTime? a, DateTime? b) {
  if (a == null || b == null) return false;
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
