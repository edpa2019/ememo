import 'package:flutter/material.dart';

import '../../core/date_format.dart';
import '../../core/theme.dart';
import '../../domain/todo_rules.dart';
import '../../state/app_controller.dart';
import '../common/dialogs.dart';
import '../common/link_dialogs.dart';

class AppSidebar extends StatelessWidget {
  const AppSidebar({super.key, required this.controller, this.onNavigate});

  final AppController controller;
  final VoidCallback? onNavigate;

  void _afterNavigate() => onNavigate?.call();

  Future<void> _createList(BuildContext context) async {
    final name = await showTextInputDialog(
      context,
      title: '新建清单',
      hintText: '例如：工作、生活、购物',
      confirmText: '创建',
      maxLength: 40,
    );
    if (name == null) return;
    controller.createList(name);
  }

  Future<void> _renameList(BuildContext context, String listId) async {
    final list = controller.data.listById(listId);
    if (list == null) return;
    final name = await showTextInputDialog(
      context,
      title: '重命名清单',
      initialValue: list.name,
      confirmText: '保存',
      maxLength: 40,
    );
    if (name == null) return;
    controller.renameList(listId, name);
  }

  Future<void> _openSettings() async {
    controller.openSettings();
    _afterNavigate();
  }

  @override
  Widget build(BuildContext context) {
    final data = controller.data;
    final now = DateTime.now();
    final myDayCount = activeTasksForView(
      data,
      view: TodoView.myDay,
      clock: now,
    ).length;
    final importantCount = activeTasksForView(
      data,
      view: TodoView.important,
      clock: now,
    ).length;
    final plannedCount = activeTasksForView(
      data,
      view: TodoView.planned,
      clock: now,
    ).length;
    final allCount = activeTasksForView(
      data,
      view: TodoView.all,
      clock: now,
    ).length;
    final customLists = data.activeLists;
    final activeLists = <String, int>{
      for (final list in customLists)
        list.id: activeTasksForView(
          data,
          view: TodoView.custom,
          listId: list.id,
          clock: now,
        ).length,
    };
    final liveMemos = data.memos.where((memo) => !memo.isDeleted).toList();
    final memoAll = liveMemos.where((memo) => !memo.isArchived).length;
    final memoPinned = liveMemos
        .where((memo) => !memo.isArchived && memo.isPinned)
        .length;
    final memoArchived = liveMemos.where((memo) => memo.isArchived).length;

    bool todoSelected(TodoView view) =>
        controller.area == AppArea.todo && controller.todoView == view;
    bool listSelected(String listId) =>
        controller.area == AppArea.todo &&
        controller.todoView == TodoView.custom &&
        controller.selectedListId == listId;
    bool memoSelected(MemoFilter filter) =>
        controller.area == AppArea.memo && controller.memoFilter == filter;

    return ColoredBox(
      color: kSidebarBackground,
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 10, 8),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [kAccent, Color(0xFF4C8DFF)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.fact_check_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'eMemo',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        Text(
                          '待办 · 备忘录',
                          style: TextStyle(fontSize: 11, color: kMutedText),
                        ),
                      ],
                    ),
                  ),
                  if (onNavigate != null)
                    IconButton(
                      tooltip: '关闭导航',
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 12),
                children: [
                  const _SectionLabel('待办'),
                  _SidebarTile(
                    icon: Icons.wb_sunny_outlined,
                    label: '我的一天',
                    count: myDayCount,
                    selected: todoSelected(TodoView.myDay),
                    onTap: () {
                      controller.openTodo(TodoView.myDay);
                      _afterNavigate();
                    },
                    onDropTask: (taskId) {
                      controller.addTaskToMyDay(taskId);
                    },
                  ),
                  _SidebarTile(
                    icon: Icons.star_border_rounded,
                    label: '重要',
                    count: importantCount,
                    selected: todoSelected(TodoView.important),
                    onTap: () {
                      controller.openTodo(TodoView.important);
                      _afterNavigate();
                    },
                  ),
                  _SidebarTile(
                    icon: Icons.event_outlined,
                    label: '已计划',
                    count: plannedCount,
                    selected: todoSelected(TodoView.planned),
                    onTap: () {
                      controller.openTodo(TodoView.planned);
                      _afterNavigate();
                    },
                  ),
                  _SidebarTile(
                    icon: Icons.checklist_rounded,
                    label: '全部',
                    count: allCount,
                    selected: todoSelected(TodoView.all),
                    onTap: () {
                      controller.openTodo(TodoView.all);
                      _afterNavigate();
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Expanded(child: _SectionLabel('我的清单')),
                      IconButton(
                        tooltip: '新建清单',
                        visualDensity: VisualDensity.compact,
                        iconSize: 19,
                        onPressed: () => _createList(context),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  if (customLists.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                      child: Text(
                        '还没有自定义清单，点击右上角 + 新建。',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                          height: 1.4,
                        ),
                      ),
                    )
                  else
                    for (final list in customLists)
                      _SidebarTile(
                        key: ValueKey('sidebar-list-${list.id}'),
                        icon: Icons.circle,
                        iconSize: 12,
                        iconColor: listColor(list.colorValue),
                        label: list.name,
                        count: activeLists[list.id] ?? 0,
                        selected: listSelected(list.id),
                        onTap: () {
                          controller.openTodo(TodoView.custom, listId: list.id);
                          _afterNavigate();
                        },
                        onDropTask: (taskId) {
                          controller.moveTaskToList(taskId, list.id);
                        },
                        trailing: SizedBox(
                          width: 28,
                          height: 30,
                          child: PopupMenuButton<String>(
                            tooltip: '清单操作',
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            icon: const Icon(Icons.more_horiz, size: 18),
                            onSelected: (value) async {
                              if (value == 'rename') {
                                await _renameList(context, list.id);
                              } else if (value == 'delete') {
                                await confirmAndDeleteList(
                                  context,
                                  controller,
                                  list.id,
                                );
                              }
                            },
                            itemBuilder: (context) => const [
                              PopupMenuItem<String>(
                                value: 'rename',
                                child: ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(Icons.edit_outlined, size: 18),
                                  title: Text('重命名'),
                                ),
                              ),
                              PopupMenuItem<String>(
                                value: 'delete',
                                child: ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  leading: Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                    color: kDanger,
                                  ),
                                  title: Text(
                                    '删除',
                                    style: TextStyle(color: kDanger),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  const SizedBox(height: 12),
                  const _SectionLabel('备忘录'),
                  _SidebarTile(
                    icon: Icons.sticky_note_2_outlined,
                    label: '全部备忘录',
                    count: memoAll,
                    selected: memoSelected(MemoFilter.all),
                    onTap: () {
                      controller.openMemoList(MemoFilter.all);
                      _afterNavigate();
                    },
                  ),
                  _SidebarTile(
                    icon: Icons.push_pin_outlined,
                    label: '已置顶',
                    count: memoPinned,
                    selected: memoSelected(MemoFilter.pinned),
                    onTap: () {
                      controller.openMemoList(MemoFilter.pinned);
                      _afterNavigate();
                    },
                  ),
                  _SidebarTile(
                    icon: Icons.archive_outlined,
                    label: '已归档',
                    count: memoArchived,
                    selected: memoSelected(MemoFilter.archived),
                    onTap: () {
                      controller.openMemoList(MemoFilter.archived);
                      _afterNavigate();
                    },
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            _SyncStatusTile(controller: controller, onTap: _openSettings),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 12, 8, 5),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: kMutedText,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.iconSize = 19,
    this.iconColor,
    this.trailing,
    this.onDropTask,
  });

  final IconData icon;
  final double iconSize;
  final Color? iconColor;
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;
  final ValueChanged<String>? onDropTask;

  @override
  Widget build(BuildContext context) {
    Widget tile = Material(
      color: selected ? Colors.white : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
          decoration: selected
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x14000000)),
                )
              : null,
          child: Row(
            children: [
              SizedBox(
                width: 22,
                child: Icon(
                  icon,
                  size: iconSize,
                  color:
                      iconColor ??
                      (selected ? kAccent : const Color(0xFF4A4F57)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: const Color(0xFF22262B),
                  ),
                ),
              ),
              if (count != null && count! > 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6, right: 4),
                  child: Text(
                    '$count',
                    style: const TextStyle(fontSize: 12, color: kMutedText),
                  ),
                ),
              ?trailing,
            ],
          ),
        ),
      ),
    );

    if (onDropTask == null) return tile;
    return DragTarget<String>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (details) => onDropTask!(details.data),
      builder: (context, candidates, rejected) {
        final hovering = candidates.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            color: hovering ? kAccent.withValues(alpha: 0.12) : null,
            border: hovering
                ? Border.all(color: kAccent.withValues(alpha: 0.55))
                : null,
          ),
          child: tile,
        );
      },
    );
  }
}

class _SyncStatusTile extends StatelessWidget {
  const _SyncStatusTile({required this.controller, required this.onTap});
  final AppController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color color;
    String title;
    String subtitle;

    if (!controller.allowWebDav) {
      icon = Icons.cloud_off_outlined;
      color = kMutedText;
      title = '浏览器本地模式';
      subtitle = '数据仅保存在此浏览器';
    } else if (!controller.canSync) {
      icon = Icons.cloud_off_outlined;
      color = kMutedText;
      title = '未配置坚果云同步';
      subtitle = '点击配置 WebDAV';
    } else {
      switch (controller.syncStatus) {
        case SyncStatus.notConfigured:
          icon = Icons.cloud_off_outlined;
          color = kMutedText;
          title = '未配置坚果云同步';
          subtitle = '点击配置 WebDAV';
        case SyncStatus.idle:
          icon = Icons.cloud_queue;
          color = kAccent;
          title = '等待同步';
          subtitle = '坚果云 WebDAV';
        case SyncStatus.syncing:
          icon = Icons.cloud_sync_outlined;
          color = kAccent;
          title = '正在同步…';
          subtitle = '坚果云 WebDAV';
        case SyncStatus.success:
          icon = Icons.cloud_done_outlined;
          color = kSuccess;
          title = '坚果云已同步';
          subtitle = controller.lastSyncAt == null
              ? '同步完成'
              : '上次 ${formatMemoTime(controller.lastSyncAt!)}';
        case SyncStatus.error:
          icon = Icons.cloud_off_outlined;
          color = kDanger;
          title = '同步失败';
          subtitle = controller.syncMessage.isEmpty
              ? '点击查看详情'
              : controller.syncMessage;
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
          child: Row(
            children: [
              if (controller.isSyncing)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, size: 19, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: kMutedText),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: kMutedText),
            ],
          ),
        ),
      ),
    );
  }
}
