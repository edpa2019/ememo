import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../domain/models/task.dart';
import '../../domain/models/task_list.dart';
import '../../domain/todo_rules.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../common/dialogs.dart';
import 'widgets/task_tile.dart';

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  final TextEditingController _composerController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _composerFocus = FocusNode(debugLabel: 'task-composer');
  final FocusNode _searchFocus = FocusNode(debugLabel: 'task-search');

  AppController? _listenedController;
  String _lastDestination = '';
  String _query = '';
  bool _batchMode = false;
  final Set<String> _selectedIds = <String>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context, listen: false);
    if (!identical(controller, _listenedController)) {
      _listenedController?.focusComposerTick.removeListener(
        _onComposerFocusRequest,
      );
      _listenedController?.focusSearchTick.removeListener(
        _onSearchFocusRequest,
      );
      _listenedController = controller;
      controller.focusComposerTick.addListener(_onComposerFocusRequest);
      controller.focusSearchTick.addListener(_onSearchFocusRequest);
    }
    final destination =
        '${controller.todoView.name}:${controller.selectedListId ?? ''}';
    if (destination != _lastDestination) {
      _lastDestination = destination;
      _searchController.clear();
      _query = '';
      _batchMode = false;
      _selectedIds.clear();
    }
  }

  @override
  void dispose() {
    _listenedController?.focusComposerTick.removeListener(
      _onComposerFocusRequest,
    );
    _listenedController?.focusSearchTick.removeListener(_onSearchFocusRequest);
    _composerController.dispose();
    _searchController.dispose();
    _composerFocus.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onComposerFocusRequest() {
    if (!mounted) return;
    if (_batchMode) setState(() => _batchMode = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composerFocus.requestFocus();
    });
  }

  void _onSearchFocusRequest() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _submitTask() {
    final controller = AppScope.of(context, listen: false);
    final text = _composerController.text;
    if (text.trim().isEmpty) return;
    final task = controller.addTaskInCurrentView(text);
    if (task != null) {
      _composerController.clear();
      _composerFocus.requestFocus();
    }
  }

  void _toggleBatchMode() {
    setState(() {
      _batchMode = !_batchMode;
      _selectedIds.clear();
    });
  }

  void _exitBatchMode() {
    if (!mounted) return;
    setState(() {
      _batchMode = false;
      _selectedIds.clear();
    });
  }

  List<String> _effectiveSelection(List<TaskModel> active) {
    final activeIds = active.map((task) => task.id).toSet();
    return active
        .map((task) => task.id)
        .where((id) => activeIds.contains(id) && _selectedIds.contains(id))
        .toList(growable: false);
  }

  Future<void> _batchMove(AppController controller, List<String> ids) async {
    if (ids.isEmpty) return;
    if (controller.data.activeLists.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('还没有清单，请先在侧边栏新建一个清单。')));
      return;
    }
    final target = await showMoveToListDialog(
      context,
      title: '移动 ${ids.length} 项到清单',
      currentListId: controller.todoView == TodoView.custom
          ? controller.selectedListId
          : null,
    );
    if (target == null) return;
    final moved = controller.batchMove(ids, target);
    _exitBatchMode();
    if (mounted && moved == 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('所选任务已经在该清单中。')));
    }
  }

  Future<void> _batchDelete(AppController controller, List<String> ids) async {
    if (ids.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: '删除 ${ids.length} 个任务？',
      message: '将永久删除所选任务及其子步骤、备注、提醒和重复规则，并解除备忘录关联。此操作无法撤销，且会同步到其他设备。',
      confirmText: '永久删除',
    );
    if (!ok) return;
    controller.batchDelete(ids);
    _exitBatchMode();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final data = controller.data;
    final view = controller.todoView;
    final list = view == TodoView.custom ? controller.selectedList : null;
    if (view == TodoView.custom && list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final now = DateTime.now();
    var active = activeTasksForView(
      data,
      view: view,
      listId: list?.id,
      clock: now,
    );
    var completed = completedTasksForView(
      data,
      view: view,
      listId: list?.id,
      clock: now,
    );

    final query = _query.trim().toLowerCase();
    if (query.isNotEmpty) {
      bool matches(TaskModel task) {
        if (task.title.toLowerCase().contains(query)) return true;
        if (task.notes.toLowerCase().contains(query)) return true;
        return task.steps.any(
          (step) => step.title.toLowerCase().contains(query),
        );
      }

      active = active.where(matches).toList(growable: false);
      completed = completed.where(matches).toList(growable: false);
    }

    final header = _viewHeader(view, list, active, completed, now);
    final selectedIds = _effectiveSelection(active);
    final allSelected =
        active.isNotEmpty && selectedIds.length == active.length;

    final narrow = MediaQuery.sizeOf(context).width < 1000;

    return ColoredBox(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(narrow ? 10 : 24, 22, 18, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (narrow)
                  IconButton(
                    tooltip: '打开导航',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    icon: const Icon(Icons.menu),
                  ),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: header.color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(header.icon, color: header.color, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        header.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        header.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: kMutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (active.isNotEmpty)
                  TextButton.icon(
                    onPressed: _toggleBatchMode,
                    icon: Icon(
                      _batchMode ? Icons.close : Icons.checklist_rtl_rounded,
                      size: 18,
                    ),
                    label: Text(_batchMode ? '取消批量' : '批量'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: '搜索任务标题、备注或子步骤',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: '清除搜索',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                fillColor: const Color(0xFFF7F8FA),
              ),
            ),
          ),
          if (_batchMode)
            _BatchBar(
              selectedCount: selectedIds.length,
              allSelected: allSelected,
              onToggleSelectAll: () {
                setState(() {
                  if (allSelected) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds
                      ..clear()
                      ..addAll(active.map((task) => task.id));
                  }
                });
              },
              onComplete: selectedIds.isEmpty
                  ? null
                  : () {
                      controller.batchComplete(selectedIds);
                      _exitBatchMode();
                    },
              onImportant: selectedIds.isEmpty
                  ? null
                  : () {
                      controller.batchSetImportant(selectedIds, true);
                      _exitBatchMode();
                    },
              onMove: selectedIds.isEmpty
                  ? null
                  : () => _batchMove(controller, selectedIds),
              onDelete: selectedIds.isEmpty
                  ? null
                  : () => _batchDelete(controller, selectedIds),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: TextField(
                controller: _composerController,
                focusNode: _composerFocus,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submitTask(),
                decoration: InputDecoration(
                  hintText: _composerHint(view),
                  prefixIcon: const Icon(
                    Icons.add_circle_outline,
                    color: kAccent,
                  ),
                  suffixIcon: IconButton(
                    tooltip: '添加任务（Enter）',
                    icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                    onPressed: _submitTask,
                  ),
                ),
              ),
            ),
          Expanded(
            child: _buildTaskArea(
              context,
              controller,
              view: view,
              listId: list?.id,
              active: active,
              completed: completed,
              canReorder: view == TodoView.myDay || view == TodoView.custom,
              showListBadge: view != TodoView.custom,
              emptyIcon: header.icon,
              isSearching: query.isNotEmpty,
            ),
          ),
        ],
      ),
    );
  }

  _TodoHeader _viewHeader(
    TodoView view,
    TaskListModel? list,
    List<TaskModel> active,
    List<TaskModel> completed,
    DateTime now,
  ) {
    switch (view) {
      case TodoView.myDay:
        final weekdays = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
        return _TodoHeader(
          title: '我的一天',
          subtitle:
              '${now.month}月${now.day}日 ${weekdays[now.weekday - 1]} · 专注今天',
          icon: Icons.wb_sunny_outlined,
          color: const Color(0xFFD99000),
        );
      case TodoView.important:
        return const _TodoHeader(
          title: '重要',
          subtitle: '重要任务会自动汇总到这里',
          icon: Icons.star_rounded,
          color: Color(0xFFD99000),
        );
      case TodoView.planned:
        return const _TodoHeader(
          title: '已计划',
          subtitle: '有截止日期或提醒的任务',
          icon: Icons.event_outlined,
          color: Color(0xFF0F7B6C),
        );
      case TodoView.all:
        return const _TodoHeader(
          title: '全部',
          subtitle: '所有未完成任务',
          icon: Icons.checklist_rounded,
          color: kAccent,
        );
      case TodoView.custom:
        return _TodoHeader(
          title: list?.name ?? '清单',
          subtitle:
              '${active.length} 项未完成${completed.isEmpty ? '' : ' · ${completed.length} 项已完成'}',
          icon: Icons.list_alt_rounded,
          color: list == null ? kAccent : listColor(list.colorValue),
        );
    }
  }

  String _composerHint(TodoView view) {
    switch (view) {
      case TodoView.myDay:
        return '添加任务到我的一天';
      case TodoView.important:
        return '添加重要任务';
      case TodoView.planned:
        return '添加今天的任务';
      case TodoView.all:
        return '添加任务（默认进入“任务”清单）';
      case TodoView.custom:
        return '添加任务';
    }
  }

  Widget _buildTaskArea(
    BuildContext context,
    AppController controller, {
    required TodoView view,
    required String? listId,
    required List<TaskModel> active,
    required List<TaskModel> completed,
    required bool canReorder,
    required bool showListBadge,
    required IconData emptyIcon,
    required bool isSearching,
  }) {
    final completedSection = _CompletedSection(
      tasks: completed,
      view: view,
      listId: listId,
      showListBadge: showListBadge,
    );
    final emptyState = _EmptyTasks(
      icon: emptyIcon,
      searching: isSearching,
      view: view,
    );

    if (active.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          if (isSearching) const _SearchNoResult() else emptyState,
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: completedSection,
          ),
        ],
      );
    }

    Widget tileAt(int index, {int? reorderIndex}) {
      final task = active[index];
      return TaskTile(
        key: ValueKey<String>('task-${task.id}'),
        task: task,
        reorderIndex: reorderIndex,
        showListBadge: showListBadge,
        batchMode: _batchMode,
        selected: _selectedIds.contains(task.id),
        onToggleSelected: () {
          setState(() {
            if (!_selectedIds.add(task.id)) _selectedIds.remove(task.id);
          });
        },
        onOpen: () => controller.selectTask(task.id),
      );
    }

    if (canReorder) {
      return ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        buildDefaultDragHandles: false,
        itemCount: active.length,
        onReorderItem: (oldIndex, newIndex) {
          controller.reorderTasks(
            view: view,
            listId: listId,
            oldIndex: oldIndex,
            newIndex: newIndex,
          );
        },
        footer: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: completedSection,
        ),
        itemBuilder: (context, index) => tileAt(index, reorderIndex: index),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      itemCount: active.length + 1,
      itemBuilder: (context, index) {
        if (index == active.length) {
          return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: completedSection,
          );
        }
        return tileAt(index);
      },
    );
  }
}

class _TodoHeader {
  const _TodoHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({
    required this.icon,
    required this.searching,
    required this.view,
  });
  final IconData icon;
  final bool searching;
  final TodoView view;

  @override
  Widget build(BuildContext context) {
    if (searching) return const _SearchNoResult();
    final title = switch (view) {
      TodoView.myDay => '今天还没有安排任务',
      TodoView.important => '还没有重要任务',
      TodoView.planned => '还没有计划中的任务',
      TodoView.all => '全部任务都完成了',
      TodoView.custom => '这个清单还是空的',
    };
    final hint = switch (view) {
      TodoView.myDay => '在上方添加任务，或从其他清单把任务拖到这里。',
      TodoView.important => '在上方添加，或把任意任务标记为重要。',
      TodoView.planned => '在上方添加今天的任务，或为任务设置截止日期和提醒。',
      TodoView.all => '在上方添加一个新任务开始吧。',
      TodoView.custom => '在上方输入任务标题，按 Enter 创建。',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52, horizontal: 20),
      child: Column(
        children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F4F9),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: kAccent.withValues(alpha: 0.75)),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: kMutedText,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchNoResult extends StatelessWidget {
  const _SearchNoResult();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 40, color: Color(0xFF9AA0AA)),
          SizedBox(height: 10),
          Text(
            '没有匹配的任务',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 4),
          Text(
            '试试更短的关键词，或检查是否在当前清单中搜索。',
            style: TextStyle(fontSize: 12.5, color: kMutedText),
          ),
        ],
      ),
    );
  }
}

class _BatchBar extends StatelessWidget {
  const _BatchBar({
    required this.selectedCount,
    required this.allSelected,
    required this.onToggleSelectAll,
    required this.onComplete,
    required this.onImportant,
    required this.onMove,
    required this.onDelete,
  });

  final int selectedCount;
  final bool allSelected;
  final VoidCallback onToggleSelectAll;
  final VoidCallback? onComplete;
  final VoidCallback? onImportant;
  final VoidCallback? onMove;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: kAccent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kAccent.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 8),
            child: Text(
              '已选 $selectedCount 项',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: false,
              child: Row(
                children: [
                  TextButton(
                    onPressed: onToggleSelectAll,
                    child: Text(allSelected ? '取消全选' : '全选'),
                  ),
                  TextButton.icon(
                    onPressed: onComplete,
                    icon: const Icon(Icons.check_circle_outline, size: 17),
                    label: const Text('完成'),
                  ),
                  TextButton.icon(
                    onPressed: onImportant,
                    icon: const Icon(Icons.star_outline_rounded, size: 17),
                    label: const Text('重要'),
                  ),
                  TextButton.icon(
                    onPressed: onMove,
                    icon: const Icon(Icons.drive_file_move_outline, size: 17),
                    label: const Text('移动'),
                  ),
                  TextButton.icon(
                    onPressed: onDelete,
                    style: TextButton.styleFrom(foregroundColor: kDanger),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('删除'),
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

class _CompletedSection extends StatelessWidget {
  const _CompletedSection({
    required this.tasks,
    required this.view,
    required this.listId,
    required this.showListBadge,
  });

  final List<TaskModel> tasks;
  final TodoView view;
  final String? listId;
  final bool showListBadge;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    final controller = AppScope.of(context, listen: false);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: PageStorageKey<String>('completed-${view.name}-${listId ?? ''}'),
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: EdgeInsets.zero,
        shape: const Border(),
        collapsedShape: const Border(),
        maintainState: true,
        leading: const Icon(
          Icons.task_alt_rounded,
          size: 19,
          color: kMutedText,
        ),
        title: Row(
          children: [
            const Text(
              '已完成',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: kMutedText,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${tasks.length}',
              style: const TextStyle(fontSize: 12, color: kMutedText),
            ),
          ],
        ),
        children: [
          for (var i = 0; i < tasks.length; i++)
            TaskTile(
              key: ValueKey<String>('done-${tasks[i].id}'),
              task: tasks[i],
              showListBadge: showListBadge,
              onOpen: () => controller.selectTask(tasks[i].id),
            ),
        ],
      ),
    );
  }
}
