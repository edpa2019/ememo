import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../domain/todo_rules.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../common/link_dialogs.dart';
import '../memo/memo_editor.dart';
import '../memo/memo_page.dart';
import '../settings/settings_page.dart';
import '../todo/task_detail_page.dart';
import '../todo/todo_page.dart';
import '../todo/widgets/task_detail_view.dart';
import 'sidebar.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const double _wideBreakpoint = 1000;

  Future<void> _deleteSelectedTask(
    BuildContext context,
    AppController controller,
  ) async {
    if (controller.area != AppArea.todo) return;
    final taskId = controller.selectedTaskId;
    if (taskId == null) return;
    await confirmAndDeleteTask(context, controller, taskId);
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts(
    BuildContext context,
    AppController controller,
  ) {
    void newAction() {
      if (controller.area == AppArea.todo) {
        controller.requestFocusComposer();
      } else if (controller.area == AppArea.memo) {
        controller.createMemo();
      }
    }

    void searchAction() {
      if (controller.area == AppArea.todo || controller.area == AppArea.memo) {
        controller.requestFocusSearch();
      }
    }

    void completeAction() {
      final taskId = controller.selectedTaskId;
      if (controller.area == AppArea.todo && taskId != null) {
        controller.toggleTaskComplete(taskId);
      }
    }

    void escapeAction() {
      if (controller.selectedTaskId != null) {
        controller.selectTask(null);
      } else if (controller.selectedMemoId != null) {
        controller.selectMemo(null);
      }
    }

    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyN, control: true): newAction,
      const SingleActivator(LogicalKeyboardKey.keyN, meta: true): newAction,
      const SingleActivator(LogicalKeyboardKey.keyF, control: true):
          searchAction,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): searchAction,
      const SingleActivator(LogicalKeyboardKey.enter, control: true):
          completeAction,
      const SingleActivator(LogicalKeyboardKey.enter, meta: true):
          completeAction,
      const SingleActivator(LogicalKeyboardKey.escape): escapeAction,
      const SingleActivator(LogicalKeyboardKey.delete): () {
        unawaited(_deleteSelectedTask(context, controller));
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _wideBreakpoint;
        final editingTask =
            controller.area == AppArea.todo &&
            controller.selectedTaskId != null;
        final editingMemo =
            controller.area == AppArea.memo &&
            controller.selectedMemoId != null;
        final fullScreen = !wide && (editingTask || editingMemo);

        Widget body;
        if (fullScreen) {
          body = editingTask
              ? TaskDetailPage(taskId: controller.selectedTaskId!)
              : MemoEditorPage(memoId: controller.selectedMemoId!);
        } else if (wide) {
          body = _buildWideBody(context, controller, constraints.maxWidth);
        } else {
          body = SafeArea(bottom: false, child: _buildNarrowBody(controller));
        }

        final drawerWidth = constraints.maxWidth < 360
            ? constraints.maxWidth * 0.88
            : 308.0;

        return Focus(
          autofocus: true,
          child: CallbackShortcuts(
            bindings: _shortcuts(context, controller),
            child: Scaffold(
              backgroundColor: Colors.white,
              drawer: (!wide && !fullScreen)
                  ? Drawer(
                      width: drawerWidth,
                      backgroundColor: kSidebarBackground,
                      surfaceTintColor: Colors.transparent,
                      child: AppSidebar(
                        controller: controller,
                        onNavigate: () {
                          final navigator = Navigator.of(context);
                          if (navigator.canPop()) navigator.pop();
                        },
                      ),
                    )
                  : null,
              body: body,
              bottomNavigationBar: (!wide && !fullScreen)
                  ? NavigationBar(
                      selectedIndex: switch (controller.area) {
                        AppArea.todo => 0,
                        AppArea.memo => 1,
                        AppArea.settings => 2,
                      },
                      height: 64,
                      backgroundColor: Colors.white,
                      surfaceTintColor: Colors.white,
                      indicatorColor: kAccent.withValues(alpha: 0.12),
                      onDestinationSelected: (index) {
                        if (index == 0) {
                          if (controller.area != AppArea.todo) {
                            controller.openTodo(TodoView.myDay);
                          }
                        } else if (index == 1) {
                          if (controller.area != AppArea.memo) {
                            controller.openMemoList(MemoFilter.all);
                          }
                        } else {
                          controller.openSettings();
                        }
                      },
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.checklist_rounded),
                          selectedIcon: Icon(
                            Icons.checklist_rounded,
                            color: kAccent,
                          ),
                          label: '待办',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.sticky_note_2_outlined),
                          selectedIcon: Icon(
                            Icons.sticky_note_2,
                            color: kAccent,
                          ),
                          label: '备忘录',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.settings_outlined),
                          selectedIcon: Icon(Icons.settings, color: kAccent),
                          label: '设置',
                        ),
                      ],
                    )
                  : null,
            ),
          ),
        );
      },
    );
  }

  Widget _buildNarrowBody(AppController controller) {
    switch (controller.area) {
      case AppArea.todo:
        return const TodoPage();
      case AppArea.memo:
        return const MemoPage(wide: false);
      case AppArea.settings:
        return const SettingsPage();
    }
  }

  Widget _buildWideBody(
    BuildContext context,
    AppController controller,
    double width,
  ) {
    final detailWidth = width >= 1400 ? 430.0 : 392.0;
    Widget content;
    switch (controller.area) {
      case AppArea.todo:
        final selectedTask = controller.selectedTask;
        content = Row(
          children: [
            const Expanded(child: TodoPage()),
            if (selectedTask != null)
              Container(
                width: detailWidth,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(left: BorderSide(color: kCardBorder)),
                ),
                child: TaskDetailView(
                  key: ValueKey<String>('detail-${selectedTask.id}'),
                  taskId: selectedTask.id,
                  onClose: () => controller.selectTask(null),
                ),
              ),
          ],
        );
      case AppArea.memo:
        content = const MemoPage(wide: true);
      case AppArea.settings:
        content = const SettingsPage();
    }

    return Row(
      children: [
        SizedBox(width: 278, child: AppSidebar(controller: controller)),
        const VerticalDivider(width: 1),
        Expanded(child: content),
      ],
    );
  }
}
