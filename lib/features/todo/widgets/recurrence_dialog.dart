import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/date_format.dart';
import '../../../domain/date_values.dart';
import '../../../domain/models/recurrence.dart';

Future<RecurrenceRule?> showRecurrenceDialog(
  BuildContext context, {
  RecurrenceRule? initial,
  DateTime? dueDate,
}) {
  return showDialog<RecurrenceRule>(
    context: context,
    builder: (dialogContext) =>
        _RecurrenceDialog(initial: initial, dueDate: dueDate),
  );
}

class _RecurrenceDialog extends StatefulWidget {
  const _RecurrenceDialog({this.initial, this.dueDate});
  final RecurrenceRule? initial;
  final DateTime? dueDate;

  @override
  State<_RecurrenceDialog> createState() => _RecurrenceDialogState();
}

class _RecurrenceDialogState extends State<_RecurrenceDialog> {
  late RecurrenceFrequency _frequency;
  late TextEditingController _intervalController;
  DateTime? _endDate;
  String? _error;

  @override
  void initState() {
    super.initState();
    _frequency = widget.initial?.frequency ?? RecurrenceFrequency.daily;
    _intervalController = TextEditingController(
      text: '${widget.initial?.interval ?? 1}',
    );
    _endDate = widget.initial?.endDate;
  }

  @override
  void dispose() {
    _intervalController.dispose();
    super.dispose();
  }

  String get _unit => switch (_frequency) {
    RecurrenceFrequency.daily => '天',
    RecurrenceFrequency.weekly => '周',
    RecurrenceFrequency.monthly => '个月',
    RecurrenceFrequency.yearly => '年',
  };

  Future<void> _pickEndDate() async {
    final now = todayDate();
    final initial =
        _endDate ??
        (widget.dueDate != null && widget.dueDate!.isAfter(now)
            ? widget.dueDate!
            : now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '选择重复结束日期',
    );
    if (picked != null) {
      setState(() => _endDate = dateOnly(picked));
    }
  }

  void _save() {
    final interval = int.tryParse(_intervalController.text.trim());
    if (interval == null || interval < 1 || interval > 999) {
      setState(() => _error = '重复间隔需为 1–999 的整数');
      return;
    }
    Navigator.of(context).pop(
      RecurrenceRule(
        frequency: _frequency,
        interval: interval,
        endDate: _endDate,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = RecurrenceRule(
      frequency: _frequency,
      interval:
          int.tryParse(_intervalController.text.trim())?.clamp(1, 999) ?? 1,
      endDate: _endDate,
    );
    return AlertDialog(
      title: const Text('重复'),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '重复频率',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final frequency in RecurrenceFrequency.values)
                  ChoiceChip(
                    label: Text(frequency.unitLabel),
                    selected: _frequency == frequency,
                    onSelected: (_) => setState(() => _frequency = frequency),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('每'),
                const SizedBox(width: 8),
                SizedBox(
                  width: 84,
                  child: TextField(
                    controller: _intervalController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    maxLength: 3,
                    decoration: const InputDecoration(counterText: ''),
                    onChanged: (_) => setState(() => _error = null),
                  ),
                ),
                const SizedBox(width: 8),
                Text(_unit),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '后重复',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFC42B1C),
                    fontSize: 12,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickEndDate,
                    icon: const Icon(Icons.event_outlined, size: 18),
                    label: Text(
                      _endDate == null
                          ? '不设置结束日期'
                          : '结束于 ${formatDueDate(_endDate)}',
                    ),
                  ),
                ),
                if (_endDate != null)
                  IconButton(
                    tooltip: '清除结束日期',
                    onPressed: () => setState(() => _endDate = null),
                    icon: const Icon(Icons.close, size: 18),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '规则：${preview.label}${widget.dueDate == null ? '（保存时会自动把截止日期设为今天）' : ''}',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF5F6672),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
