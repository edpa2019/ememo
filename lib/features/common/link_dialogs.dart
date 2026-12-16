import 'package:flutter/material.dart';

import '../../state/app_controller.dart';
import 'dialogs.dart';

Future<void> showLinkMemosDialog(
  BuildContext context,
  AppController controller,
  String taskId,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) =>
        _LinkMemosDialog(controller: controller, taskId: taskId),
  );
}

Future<void> showLinkTasksDialog(
  BuildContext context,
  AppController controller,
  String memoId,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) =>
        _LinkTasksDialog(controller: controller, memoId: memoId),
  );
}

class _LinkMemosDialog extends StatefulWidget {
  const _LinkMemosDialog({required this.controller, required this.taskId});
  final AppController controller;
  final String taskId;

  @override
  State<_LinkMemosDialog> createState() => _LinkMemosDialogState();
}

class _LinkMemosDialogState extends State<_LinkMemosDialog> {
  @override
  Widget build(BuildContext context) {
    final memos =
        widget.controller.data.memos.where((memo) => !memo.isDeleted).toList()
          ..sort((a, b) {
            if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
            return b.updatedAt.compareTo(a.updatedAt);
          });

    return AlertDialog(
      title: const Text('关联备忘录'),
      content: SizedBox(
        width: 540,
        height: 440,
        child: memos.isEmpty
            ? const Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('还没有备忘录。请先切换到“备忘录”模块新建一条，再回来关联。'),
                ),
              )
            : ListView.builder(
                itemCount: memos.length,
                itemBuilder: (context, index) {
                  final memo = memos[index];
                  final linked =
                      widget.controller.data
                          .memoById(memo.id)
                          ?.linkedTaskIds
                          .contains(widget.taskId) ??
                      false;
                  final subtitleParts = <String>[
                    if (memo.isArchived) '已归档',
                    if (memo.category != null) memo.category!,
                    if (memo.tags.isNotEmpty) memo.tags.join(' · '),
                  ];
                  return CheckboxListTile(
                    value: linked,
                    title: Text(
                      memo.title.trim().isEmpty ? '无标题备忘录' : memo.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: subtitleParts.isEmpty
                        ? null
                        : Text(subtitleParts.join(' · ')),
                    onChanged: (value) {
                      if (value == true) {
                        widget.controller.linkTaskToMemo(
                          memo.id,
                          widget.taskId,
                        );
                      } else {
                        widget.controller.unlinkTaskFromMemo(
                          memo.id,
                          widget.taskId,
                        );
                      }
                      setState(() {});
                    },
                  );
                },
              ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('完成'),
        ),
      ],
    );
  }
}

class _LinkTasksDialog extends StatefulWidget {
  const _LinkTasksDialog({required this.controller, required this.memoId});
  final AppController controller;
  final String memoId;

  @override
  State<_LinkTasksDialog> createState() => _LinkTasksDialogState();
}

class _LinkTasksDialogState extends State<_LinkTasksDialog> {
  @override
  Widget build(BuildContext context) {
    final data = widget.controller.data;
    final tasks =
        data.tasks
            .where(
              (task) => !task.isDeleted && data.listById(task.listId) != null,
            )
            .toList()
          ..sort((a, b) {
            if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
            return b.updatedAt.compareTo(a.updatedAt);
          });
    final memo = data.memoById(widget.memoId);
    final linkedIds = memo?.linkedTaskIds.toSet() ?? <String>{};

    return AlertDialog(
      title: const Text('关联待办任务'),
      content: SizedBox(
        width: 540,
        height: 440,
        child: tasks.isEmpty
            ? const Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('还没有待办任务。请先在“待办”模块创建任务，再回来关联。'),
                ),
              )
            : ListView.builder(
                itemCount: tasks.length,
                itemBuilder: (context, index) {
                  final task = tasks[index];
                  final list = data.listById(task.listId);
                  return CheckboxListTile(
                    value: linkedIds.contains(task.id),
                    title: Text(
                      task.title.trim().isEmpty ? '无标题任务' : task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${list?.name ?? '清单'}${task.isCompleted ? ' · 已完成' : ''}',
                    ),
                    onChanged: (value) {
                      if (value == true) {
                        widget.controller.linkTaskToMemo(
                          widget.memoId,
                          task.id,
                        );
                      } else {
                        widget.controller.unlinkTaskFromMemo(
                          widget.memoId,
                          task.id,
                        );
                      }
                      setState(() {});
                    },
                  );
                },
              ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('完成'),
        ),
      ],
    );
  }
}

/// Shared helper used by sidebar list menus and task context menus.
Future<void> confirmAndDeleteList(
  BuildContext context,
  AppController controller,
  String listId,
) async {
  final list = controller.data.listById(listId);
  if (list == null) return;
  final count = controller.data.tasks
      .where((task) => !task.isDeleted && task.listId == listId)
      .length;
  final ok = await showConfirmDialog(
    context,
    title: '删除清单“${list.name}”？',
    message:
        '将同时永久删除该清单中的 $count 个任务及其子步骤、提醒和重复规则，并解除相关备忘录的关联。此操作无法撤销，且会同步到其他设备。',
    confirmText: '永久删除',
  );
  if (ok) controller.deleteList(listId);
}

Future<void> confirmAndDeleteTask(
  BuildContext context,
  AppController controller,
  String taskId,
) async {
  final task = controller.data.taskById(taskId);
  if (task == null) return;
  final title = task.title.trim().isEmpty ? '无标题任务' : task.title;
  final ok = await showConfirmDialog(
    context,
    title: '删除任务？',
    message: '将永久删除“$title”及其子步骤、备注、提醒和重复规则，并解除备忘录关联。此操作无法撤销，且会同步到其他设备。',
    confirmText: '永久删除',
  );
  if (ok) controller.deleteTask(taskId);
}
