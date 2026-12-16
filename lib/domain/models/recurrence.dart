import '../date_values.dart';

enum RecurrenceFrequency {
  daily('每天'),
  weekly('每周'),
  monthly('每月'),
  yearly('每年');

  const RecurrenceFrequency(this.unitLabel);
  final String unitLabel;

  static RecurrenceFrequency fromName(Object? value) {
    return RecurrenceFrequency.values.firstWhere(
      (item) => item.name == value,
      orElse: () => RecurrenceFrequency.daily,
    );
  }
}

class RecurrenceRule {
  const RecurrenceRule({
    required this.frequency,
    this.interval = 1,
    this.endDate,
  }) : assert(interval >= 1);

  final RecurrenceFrequency frequency;
  final int interval;

  /// Inclusive last date on which a generated occurrence may fall.
  final DateTime? endDate;

  String get label {
    if (interval == 1) return frequency.unitLabel;
    return '每 $interval ${switch (frequency) {
      RecurrenceFrequency.daily => '天',
      RecurrenceFrequency.weekly => '周',
      RecurrenceFrequency.monthly => '个月',
      RecurrenceFrequency.yearly => '年',
    }}';
  }

  RecurrenceRule copyWith({
    RecurrenceFrequency? frequency,
    int? interval,
    DateTime? endDate,
    bool clearEndDate = false,
  }) {
    return RecurrenceRule(
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'frequency': frequency.name,
    'interval': interval,
    'endDate': encodeDateOnly(endDate),
  };

  factory RecurrenceRule.fromJson(Map<String, dynamic> json) {
    return RecurrenceRule(
      frequency: RecurrenceFrequency.fromName(json['frequency']),
      interval: ((json['interval'] as num?)?.toInt() ?? 1).clamp(1, 999),
      endDate: decodeDateOnly(json['endDate']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RecurrenceRule &&
      other.frequency == frequency &&
      other.interval == interval &&
      other.endDate == endDate;

  @override
  int get hashCode => Object.hash(frequency, interval, endDate);
}
