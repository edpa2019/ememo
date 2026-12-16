import 'package:flutter/material.dart';

import '../../../core/date_format.dart';
import '../../../core/theme.dart';
import '../../../domain/date_values.dart';
import '../../../domain/models/memo.dart';
import '../../../domain/models/task.dart';
import '../../../domain/todo_rules.dart';
import '../../../state/app_controller.dart';
import '../../../state/app_scope.dart';
import '../../common/dialogs.dart';
import '../../common/link_dialogs.dart';
import 'recurrence_dialog.dart';

class TaskDetailView extends StatefulWidget {
  const TaskDetailView({super.key, required this.taskId, this.onClose});

  final String taskId;

  /// Non-null on desktop, where the detail is an inline right-hand panel.
  final VoidCallback? onClose;

  @override
  State<TaskDetailView> createState() => _TaskDetailViewState();
}

class _TaskDetailViewState extends State<TaskDetailView> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _stepController = TextEditingController();
  final FocusNode _titleFocus = FocusNode(debugLabel: 'task-title');
  final FocusNode _notesFocus = FocusNode(debugLabel: 'task-notes');
  final FocusNode _stepFocus = FocusNode(debugLabel: 'task-step');

  String? _loadedTaskId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context, listen: false);
    final task = controller.data.taskById(widget.taskId);
    if (task == null) return;
    if (_loadedTaskId != task.id) {
      _loadedTaskId = task.id;
      _titleController.text = task.title;
      _notesController.text = task.notes;
      _stepController.clear();
    } else {
      // Adopt remote edits from sync unless the user is actively typing here.
      if (!_titleFocus.hasFocus && _titleController.text != task.title) {
        _titleController.text = task.title;
      }
      if (!_notesFocus.hasFocus && _notesController.text != task.notes) {
        _notesController.text = task.notes;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _stepController.dispose();
    _titleFocus.dispose();
    _notesFocus.dispose();
    _stepFocus.dispose();
    super.dispose();
  }

  void _addStep(AppController controller) {
    final text = _stepController.text.trim();
    if (text.isEmpty) return;
    controller.addTaskStep(widget.taskId, text);
    _stepController.clear();
    _stepFocus.requestFocus();
  }

  Future<void> _pickDueDate(AppController controller, TaskModel task) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: task.dueDate ?? todayDate(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '选择截止日期',
    );
    if (picked == null || !mounted) return;
    controller.setTaskDueDate(task.id, picked);
  }

  Future<void> _pickReminder(AppController controller, TaskModel task) async {
    final now = DateTime.now();
    final initial = task.reminderAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: '选择提醒日期',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: '选择提醒时间',
    );
    if (time == null || !mounted) return;
    final reminder = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    controller.setTaskReminder(task.id, reminder);
    if (reminder.isBefore(DateTime.now())) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('提醒时间早于当前时间，不会触发系统通知。')));
    }
  }

  Future<void> _editRecurrence(AppController controller, TaskModel task) async {
    final rule = await showRecurrenceDialog(
      context,
      initial: task.recurrence,
      dueDate: task.dueDate,
    );
    if (rule == null || !mounted) return;
    controller.setTaskRecurrence(task.id, rule);
  }

  Future<void> _moveTask(AppController controller, TaskModel task) async {
    final target = await showMoveToListDialog(
      context,
      title: '移动到清单',
      currentListId: task.listId,
    );
    if (target == null || !mounted) return;
    controller.moveTaskToList(task.id, target);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final task = controller.data.taskById(widget.taskId);
    if (task == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 40,
              color: Color(0xFF9AA0AA),
            ),
            const SizedBox(height: 10),
            const Text('这个任务已不存在'),
            if (widget.onClose != null) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: widget.onClose, child: const Text('关闭')),
            ],
          ],
        ),
      );
    }

    final list = controller.data.listById(task.listId);
    final linkedMemos = controller.memosForTask(task.id);
    final overdue = isTaskOverdue(task);

    return ColoredBox(
      color: Colors.white,
      child: Column(
        children: [
          if (widget.onClose != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 10, 0),
              child: Row(
                children: [
                  const Icon(
                    Icons.article_outlined,
                    size: 18,
                    color: kMutedText,
                  ),
                  const SizedBox(width: 7),
                  const Text(
                    '任务详情',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: kMutedText,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '关闭详情（Esc）',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                22,
                widget.onClose == null ? 18 : 2,
                22,
                30,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Checkbox(
                          value: task.isCompleted,
                          shape: const CircleBorder(),
                          side: BorderSide(
                            color: task.isCompleted
                                ? kAccent
                                : const Color(0xFF8A9099),
                            width: 1.8,
                          ),
                          activeColor: kAccent,
                          onChanged: (_) =>
                              controller.toggleTaskComplete(task.id),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _titleController,
                          focusNode: _titleFocus,
                          maxLines: null,
                          onChanged: (value) =>
                              controller.updateTaskTitle(task.id, value),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                            color: task.isCompleted
                                ? kMutedText
                                : const Color(0xFF1B1F24),
                            decoration: task.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                          decoration: const InputDecoration(
                            hintText: '任务标题',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 6),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        selected: task.isImportant,
                        showCheckmark: false,
                        avatar: Icon(
                          task.isImportant
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 18,
                          color: task.isImportant
                              ? const Color(0xFFD99000)
                              : kMutedText,
                        ),
                        label: const Text('重要'),
                        selectedColor: const Color(0xFFFFF3D6),
                        side: BorderSide(
                          color: task.isImportant
                              ? const Color(0xFFE8C574)
                              : kCardBorder,
                        ),
                        onSelected: (value) =>
                            controller.setTaskImportant(task.id, value),
                      ),
                      FilterChip(
                        selected: task.inMyDay,
                        showCheckmark: false,
                        avatar: Icon(
                          Icons.wb_sunny_outlined,
                          size: 17,
                          color: task.inMyDay
                              ? const Color(0xFFD99000)
                              : kMutedText,
                        ),
                        label: const Text('我的一天'),
                        selectedColor: const Color(0xFFFFF6E3),
                        side: BorderSide(
                          color: task.inMyDay
                              ? const Color(0xFFE8C574)
                              : kCardBorder,
                        ),
                        onSelected: (value) =>
                            controller.setTaskInMyDay(task.id, value),
                      ),
                      if (list != null)
                        Chip(
                          avatar: CircleAvatar(
                            radius: 5,
                            backgroundColor: listColor(list.colorValue),
                          ),
                          label: Text(list.name),
                          visualDensity: VisualDensity.compact,
                          side: const BorderSide(color: kCardBorder),
                          backgroundColor: Colors.white,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 4),
                  _DetailRow(
                    icon: Icons.event_outlined,
                    label: '截止日期',
                    value: task.dueDate == null
                        ? '添加日期'
                        : formatDueDateFull(task.dueDate),
                    valueColor: overdue ? kDanger : null,
                    onTap: () => _pickDueDate(controller, task),
                    onClear: task.dueDate == null
                        ? null
                        : () => controller.setTaskDueDate(task.id, null),
                    clearTooltip: '清除截止日期',
                  ),
                  _DetailRow(
                    icon: Icons.notifications_none_rounded,
                    label: '提醒',
                    value: task.reminderAt == null
                        ? '添加提醒'
                        : formatReminderFull(task.reminderAt!),
                    onTap: () => _pickReminder(controller, task),
                    onClear: task.reminderAt == null
                        ? null
                        : () => controller.setTaskReminder(task.id, null),
                    clearTooltip: '清除提醒',
                  ),
                  _DetailRow(
                    icon: Icons.repeat_rounded,
                    label: '重复',
                    value: task.recurrence?.label ?? '不重复',
                    onTap: () => _editRecurrence(controller, task),
                    onClear: task.recurrence == null
                        ? null
                        : () => controller.setTaskRecurrence(task.id, null),
                    clearTooltip: '清除重复',
                  ),
                  _DetailRow(
                    icon: Icons.folder_outlined,
                    label: '所在清单',
                    value: list?.name ?? '清单不可用',
                    onTap: list == null
                        ? null
                        : () => _moveTask(controller, task),
                  ),
                  const SizedBox(height: 10),
                  const Divider(),
                  const SizedBox(height: 14),
                  _SectionHeader(
                    icon: Icons.checklist_rounded,
                    title: '子步骤',
                    trailing: task.steps.isEmpty
                        ? null
                        : Text(
                            '${task.completedStepCount}/${task.steps.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: kMutedText,
                            ),
                          ),
                  ),
                  if (task.steps.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: Text(
                        '把任务拆成更小的步骤，逐一完成。',
                        style: TextStyle(fontSize: 12.5, color: kMutedText),
                      ),
                    )
                  else
                    for (final step in task.steps)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 32,
                              height: 32,
                              child: Checkbox(
                                value: step.isCompleted,
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                onChanged: (_) =>
                                    controller.toggleTaskStep(task.id, step.id),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                step.title,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: step.isCompleted
                                      ? kMutedText
                                      : const Color(0xFF23272D),
                                  decoration: step.isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: '删除子步骤',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed: () =>
                                  controller.removeTaskStep(task.id, step.id),
                              icon: const Icon(Icons.close, color: kMutedText),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _stepController,
                    focusNode: _stepFocus,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addStep(controller),
                    decoration: InputDecoration(
                      hintText: '添加子步骤',
                      prefixIcon: const Icon(Icons.add, size: 19),
                      suffixIcon: IconButton(
                        tooltip: '添加子步骤',
                        onPressed: () => _addStep(controller),
                        icon: const Icon(
                          Icons.keyboard_return_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 14),
                  const _SectionHeader(icon: Icons.notes_rounded, title: '备注'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _notesController,
                    focusNode: _notesFocus,
                    minLines: 4,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    onChanged: (value) =>
                        controller.updateTaskNotes(task.id, value),
                    decoration: const InputDecoration(
                      hintText: '添加备注…',
                      fillColor: Color(0xFFFAFBFC),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 10),
                  _SectionHeader(
                    icon: Icons.sticky_note_2_outlined,
                    title: '关联备忘录',
                    trailing: TextButton.icon(
                      onPressed: () =>
                          showLinkMemosDialog(context, controller, task.id),
                      icon: const Icon(Icons.add_link_rounded, size: 17),
                      label: const Text('关联'),
                    ),
                  ),
                  if (linkedMemos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 2, bottom: 4),
                      child: Text(
                        '把长期背景或资料记在备忘录里，再关联到这个任务。',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: kMutedText,
                          height: 1.45,
                        ),
                      ),
                    )
                  else
                    for (final memo in linkedMemos)
                      _LinkedMemoRow(
                        memo: memo,
                        onOpen: () => controller.openMemoById(memo.id),
                        onUnlink: () =>
                            controller.unlinkTaskFromMemo(memo.id, task.id),
                      ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          task.isCompleted && task.completedAt != null
                              ? '完成于 ${formatReminder(task.completedAt!)}'
                              : '创建于 ${formatListDate(task.createdAt)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: kMutedText,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: kDanger),
                        onPressed: () =>
                            confirmAndDeleteTask(context, controller, task.id),
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('删除任务'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.onTap,
    this.onClear,
    this.clearTooltip,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final VoidCallback? onTap;
  final VoidCallback? onClear;
  final String? clearTooltip;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 19, color: kMutedText),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontSize: 11, color: kMutedText),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: valueColor ?? const Color(0xFF22262B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              IconButton(
                tooltip: clearTooltip ?? '清除',
                visualDensity: VisualDensity.compact,
                iconSize: 17,
                onPressed: onClear,
                icon: const Icon(Icons.close, color: kMutedText),
              )
            else if (onTap != null)
              const Icon(Icons.chevron_right, size: 19, color: kMutedText),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: kMutedText),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _LinkedMemoRow extends StatelessWidget {
  const _LinkedMemoRow({
    required this.memo,
    required this.onOpen,
    required this.onUnlink,
  });
  final MemoModel memo;
  final VoidCallback onOpen;
  final VoidCallback onUnlink;

  @override
  Widget build(BuildContext context) {
    final title = memo.title.trim().isEmpty ? '无标题备忘录' : memo.title.trim();
    final plainBody = memo.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    final subtitle = plainBody.isEmpty ? (memo.category ?? '备忘录') : plainBody;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5D6),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.sticky_note_2_outlined,
                size: 18,
                color: Color(0xFF9D6B00),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kMutedText),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '打开备忘录',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: onOpen,
              icon: const Icon(Icons.open_in_new_rounded, color: kMutedText),
            ),
            IconButton(
              tooltip: '解除关联',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: onUnlink,
              icon: const Icon(Icons.link_off_rounded, color: kMutedText),
            ),
          ],
        ),
      ),
    );
  }
}
