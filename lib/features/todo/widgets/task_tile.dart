import 'package:flutter/material.dart';

import '../../../core/date_format.dart';
import '../../../core/theme.dart';
import '../../../domain/date_values.dart';
import '../../../domain/models/task.dart';
import '../../../domain/models/task_list.dart';
import '../../../domain/todo_rules.dart';
import '../../../state/app_controller.dart';
import '../../../state/app_scope.dart';
import '../../common/dialogs.dart';
import '../../common/link_dialogs.dart';

enum _TaskAction {
  toggleComplete,
  toggleImportant,
  toggleMyDay,
  rescheduleTomorrow,
  move,
  delete,
}

class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.onOpen,
    this.reorderIndex,
    this.showListBadge = false,
    this.batchMode = false,
    this.selected = false,
    this.onToggleSelected,
  });

  final TaskModel task;
  final VoidCallback onOpen;
  final int? reorderIndex;
  final bool showListBadge;
  final bool batchMode;
  final bool selected;
  final VoidCallback? onToggleSelected;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context, listen: false);
    final compact = MediaQuery.sizeOf(context).width < 700;
    final done = task.isCompleted;

    final row = _buildRow(context, controller, compact: compact, done: done);

    if (batchMode) {
      return Material(
        color: selected ? kAccent.withValues(alpha: 0.07) : Colors.transparent,
        child: row,
      );
    }

    final dismissible = Dismissible(
      key: ValueKey<String>('dismiss-${task.id}-${done ? 'done' : 'active'}'),
      direction: done
          ? DismissDirection.endToStart
          : DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          final title = task.title.trim().isEmpty ? '无标题任务' : task.title.trim();
          return showConfirmDialog(
            context,
            title: '删除任务？',
            message:
                '将永久删除“$title”及其子步骤、备注、提醒和重复规则，并解除备忘录关联。此操作无法撤销，且会同步到其他设备。',
            confirmText: '永久删除',
          );
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          controller.toggleTaskComplete(task.id);
        } else {
          controller.deleteTask(task.id);
        }
      },
      background: done
          ? null
          : Container(
              color: kSuccess,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: Colors.white,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Text(
                    '完成',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
      secondaryBackground: Container(
        color: kDanger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '删除',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(width: 8),
            Icon(Icons.delete_outline, color: Colors.white, size: 20),
          ],
        ),
      ),
      child: row,
    );

    // Completed rows are not drag sources. Active rows can be dragged onto a
    // sidebar list or "My Day" for cross-list moves while the handle reorders
    // within the current list.
    if (done) return dismissible;
    return LongPressDraggable<String>(
      data: task.id,
      feedback: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 18,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.drag_indicator, size: 18, color: kMutedText),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    task.title.trim().isEmpty ? '无标题任务' : task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.38, child: dismissible),
      child: dismissible,
    );
  }

  Widget _buildRow(
    BuildContext context,
    AppController controller, {
    required bool compact,
    required bool done,
  }) {
    final list = controller.data.listById(task.listId);
    final chips = _buildMetaChips(controller, list, compact);
    final hasTitle = task.title.trim().isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: batchMode ? onToggleSelected : onOpen,
        onSecondaryTapDown: batchMode
            ? null
            : (details) =>
                  _openContextMenu(context, controller, details.globalPosition),
        child: Container(
          padding: EdgeInsets.fromLTRB(compact ? 8 : 14, 9, compact ? 4 : 8, 9),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0x0F000000))),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (batchMode)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Checkbox(
                    value: selected,
                    onChanged: (_) => onToggleSelected?.call(),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Checkbox(
                    value: done,
                    shape: const CircleBorder(),
                    side: BorderSide(
                      color: done ? kAccent : const Color(0xFF8A9099),
                      width: 1.8,
                    ),
                    activeColor: kAccent,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (_) => controller.toggleTaskComplete(task.id),
                  ),
                ),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasTitle ? task.title : '无标题任务',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.35,
                          fontWeight: FontWeight.w500,
                          color: done
                              ? const Color(0xFF858B95)
                              : const Color(0xFF1F2328),
                          decoration: done ? TextDecoration.lineThrough : null,
                          decorationColor: const Color(0xFF858B95),
                        ),
                      ),
                      if (chips.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: chips,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (!batchMode) ...[
                if (reorderIndex != null)
                  ReorderableDragStartListener(
                    index: reorderIndex!,
                    child: Tooltip(
                      message: '拖动排序',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 5,
                        ),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 19,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ),
                  ),
                if (compact)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      task.isImportant
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 18,
                      color: task.isImportant
                          ? const Color(0xFFF2A900)
                          : Colors.grey.shade400,
                    ),
                  )
                else
                  IconButton(
                    tooltip: task.isImportant ? '取消重要' : '标记为重要',
                    onPressed: () => controller.toggleTaskImportant(task.id),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                    icon: Icon(
                      task.isImportant
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 20,
                      color: task.isImportant
                          ? const Color(0xFFF2A900)
                          : Colors.grey.shade500,
                    ),
                  ),
                SizedBox(
                  width: 32,
                  height: 34,
                  child: PopupMenuButton<_TaskAction>(
                    tooltip: '任务操作',
                    padding: EdgeInsets.zero,
                    iconSize: 19,
                    icon: Icon(Icons.more_horiz, color: Colors.grey.shade600),
                    onSelected: (action) =>
                        _handleAction(context, controller, action),
                    itemBuilder: (_) => _menuItems(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildMetaChips(
    AppController controller,
    TaskListModel? list,
    bool compact,
  ) {
    final chips = <Widget>[];
    final now = DateTime.now();

    if (showListBadge && list != null) {
      chips.add(
        _MetaPill(
          label: list.name,
          color: listColor(list.colorValue),
          dotColor: listColor(list.colorValue),
        ),
      );
    }

    if (task.dueDate != null) {
      final overdue = isTaskOverdue(task, clock: now);
      final today = isSameCalendarDay(task.dueDate, now);
      final color = overdue ? kDanger : (today ? kAccent : kMutedText);
      chips.add(
        _MetaPill(
          icon: Icons.event_outlined,
          label: formatDueDate(task.dueDate, clock: now),
          color: color,
        ),
      );
    }

    if (task.reminderAt != null) {
      chips.add(
        _MetaPill(
          icon: Icons.notifications_none_rounded,
          label: formatReminder(task.reminderAt!, clock: now),
          color: kMutedText,
        ),
      );
    }

    if (task.steps.isNotEmpty) {
      chips.add(
        _MetaPill(
          icon: Icons.checklist_rounded,
          label: '${task.completedStepCount}/${task.steps.length}',
          color: kMutedText,
        ),
      );
    }

    if (task.recurrence != null && !compact) {
      chips.add(
        _MetaPill(
          icon: Icons.repeat_rounded,
          label: task.recurrence!.label,
          color: kMutedText,
        ),
      );
    }
    return chips;
  }

  List<PopupMenuEntry<_TaskAction>> _menuItems() {
    return <PopupMenuEntry<_TaskAction>>[
      _menuItem(
        _TaskAction.toggleComplete,
        task.isCompleted ? Icons.undo_rounded : Icons.check_circle_outline,
        task.isCompleted ? '标记为未完成' : '完成',
      ),
      _menuItem(
        _TaskAction.toggleImportant,
        task.isImportant ? Icons.star_outline_rounded : Icons.star_rounded,
        task.isImportant ? '取消重要' : '标记为重要',
      ),
      _menuItem(
        _TaskAction.toggleMyDay,
        Icons.wb_sunny_outlined,
        task.inMyDay ? '从我的一天移除' : '添加到我的一天',
      ),
      _menuItem(
        _TaskAction.rescheduleTomorrow,
        Icons.event_repeat_outlined,
        '改期到明天',
      ),
      _menuItem(_TaskAction.move, Icons.drive_file_move_outline, '移动到…'),
      const PopupMenuDivider(height: 8),
      _menuItem(_TaskAction.delete, Icons.delete_outline, '删除', color: kDanger),
    ];
  }

  PopupMenuItem<_TaskAction> _menuItem(
    _TaskAction action,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return PopupMenuItem<_TaskAction>(
      value: action,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 18, color: color ?? const Color(0xFF444A52)),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: color, fontSize: 13.5)),
        ],
      ),
    );
  }

  Future<void> _openContextMenu(
    BuildContext context,
    AppController controller,
    Offset globalPosition,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final local = overlay.globalToLocal(globalPosition);
    final action = await showMenu<_TaskAction>(
      context: context,
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        overlay.size.width - local.dx,
        overlay.size.height - local.dy,
      ),
      items: _menuItems(),
    );
    if (action == null || !context.mounted) return;
    await _handleAction(context, controller, action);
  }

  Future<void> _handleAction(
    BuildContext context,
    AppController controller,
    _TaskAction action,
  ) async {
    switch (action) {
      case _TaskAction.toggleComplete:
        controller.toggleTaskComplete(task.id);
      case _TaskAction.toggleImportant:
        controller.toggleTaskImportant(task.id);
      case _TaskAction.toggleMyDay:
        controller.toggleTaskInMyDay(task.id);
      case _TaskAction.rescheduleTomorrow:
        final now = DateTime.now();
        controller.setTaskDueDate(
          task.id,
          DateTime(now.year, now.month, now.day + 1),
        );
      case _TaskAction.move:
        final target = await showMoveToListDialog(
          context,
          title: '移动任务到清单',
          currentListId: task.listId,
        );
        if (target != null) controller.moveTaskToList(task.id, target);
      case _TaskAction.delete:
        await confirmAndDeleteTask(context, controller, task.id);
    }
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    required this.color,
    this.icon,
    this.dotColor,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dotColor != null)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          )
        else if (icon != null)
          Padding(
            padding: const EdgeInsets.only(right: 3),
            child: Icon(icon, size: 13, color: color),
          ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
