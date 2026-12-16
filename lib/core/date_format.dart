import '../domain/date_values.dart';

String _two(int value) => value.toString().padLeft(2, '0');

String formatClock(DateTime value) =>
    '${_two(value.hour)}:${_two(value.minute)}';

/// "今天", "明天", "昨天", "周三", "12月20日", "2027年1月3日".
String formatDueDate(DateTime? date, {DateTime? clock}) {
  if (date == null) return '无截止日期';
  final today = todayDate(clock);
  final target = dateOnly(date);
  final delta = DateTime.utc(
    target.year,
    target.month,
    target.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (delta == 0) return '今天';
  if (delta == 1) return '明天';
  if (delta == -1) return '昨天';
  if (delta > 1 && delta < 7) {
    const labels = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return labels[target.weekday - 1];
  }
  if (target.year == today.year) return '${target.month}月${target.day}日';
  return '${target.year}年${target.month}月${target.day}日';
}

String formatDueDateFull(DateTime? date, {DateTime? clock}) {
  if (date == null) return '无截止日期';
  final target = dateOnly(date);
  final today = todayDate(clock);
  final weekday = const <String>[
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ][target.weekday - 1];
  final label = formatDueDate(target, clock: clock);
  if (target.year == today.year && !label.contains('周')) {
    return '$label · $weekday';
  }
  return '$label · $weekday';
}

String formatReminder(DateTime value, {DateTime? clock}) {
  final local = value.toLocal();
  return '${formatDueDate(local, clock: clock)} ${formatClock(local)}';
}

String formatReminderFull(DateTime value) {
  final local = value.toLocal();
  return '${local.year}年${local.month}月${local.day}日 ${formatClock(local)}';
}

String formatMemoTime(DateTime value, {DateTime? clock}) {
  final local = value.toLocal();
  final today = todayDate(clock);
  final target = dateOnly(local);
  final delta = DateTime.utc(
    target.year,
    target.month,
    target.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  if (delta == 0) return '今天 ${formatClock(local)}';
  if (delta == -1) return '昨天 ${formatClock(local)}';
  if (target.year == today.year) return '${target.month}月${target.day}日';
  return '${target.year}年${target.month}月${target.day}日';
}

String formatListDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}年${local.month}月${local.day}日 ${formatClock(local)}';
}

String formatRecurrenceSummary({required String label, DateTime? endDate}) {
  if (endDate == null) return label;
  return '$label（至${endDate.year == DateTime.now().year ? '${endDate.month}月${endDate.day}日' : '${endDate.year}年${endDate.month}月${endDate.day}日'}）';
}
