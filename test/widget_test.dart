import 'package:ememo/app.dart';
import 'package:ememo/features/memo/memo_editor.dart';
import 'package:ememo/features/todo/widgets/task_detail_view.dart';
import 'package:ememo/domain/todo_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  testWidgets(
    'desktop shell shows seeded tasks, opens detail and switches to memos',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final f = createTestController(addTearDownDispose: false);
      final controller = f.controller;
      await controller.initialize();
      final list = controller.createList('工作')!;
      controller.openTodo(TodoView.custom, listId: list.id);
      final task = controller.addTaskInCurrentView('测试任务')!;
      controller.addTaskStep(task.id, '第一步');
      controller.setTaskImportant(task.id, true);
      final memo = controller.createMemo()!;
      controller.updateMemoTitle(memo.id, '长期记忆');
      controller.updateMemoBody(memo.id, '# 标题\n- 内容');
      controller.linkTaskToMemo(memo.id, task.id);
      controller.openTodo(TodoView.custom, listId: list.id);

      try {
        await tester.pumpWidget(EMemoApp(controller: controller));
        await tester.pumpAndSettle();

        expect(find.text('我的一天'), findsWidgets);
        expect(find.text('工作'), findsWidgets);
        expect(find.text('测试任务'), findsOneWidget);

        await tester.tap(find.text('测试任务'));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailView), findsOneWidget);
        expect(find.text('任务详情'), findsOneWidget);
        expect(find.text('第一步'), findsOneWidget);
        expect(find.text('关联备忘录'), findsOneWidget);
        expect(find.text('长期记忆'), findsOneWidget);

        await tester.tap(find.byTooltip('关闭详情（Esc）'));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailView), findsNothing);

        await tester.tap(find.text('全部备忘录'));
        await tester.pumpAndSettle();
        expect(find.text('长期记忆'), findsOneWidget);

        await tester.tap(find.text('长期记忆'));
        await tester.pumpAndSettle();
        expect(find.byType(MemoEditorView), findsOneWidget);
        expect(find.text('长期记忆'), findsWidgets);

        expect(tester.takeException(), isNull);
      } finally {
        controller.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'mobile shell uses bottom navigation and full-screen memo editor',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final f = createTestController(addTearDownDispose: false);
      final controller = f.controller;
      await controller.initialize();
      controller.addTaskInCurrentView('移动端任务');
      final memo = controller.createMemo()!;
      controller.updateMemoTitle(memo.id, '移动端备忘录');
      controller.openTodo(TodoView.myDay);

      try {
        await tester.pumpWidget(EMemoApp(controller: controller));
        await tester.pumpAndSettle();

        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.text('移动端任务'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.sticky_note_2_outlined).last);
        await tester.pumpAndSettle();
        expect(find.text('移动端备忘录'), findsOneWidget);
        expect(find.text('新建'), findsWidgets);

        await tester.tap(find.text('移动端备忘录'));
        await tester.pumpAndSettle();
        expect(find.byType(MemoEditorView), findsOneWidget);
        expect(find.byTooltip('返回备忘录列表（Esc）'), findsOneWidget);

        await tester.tap(find.byTooltip('返回备忘录列表（Esc）'));
        await tester.pumpAndSettle();
        expect(find.byType(MemoEditorView), findsNothing);
        expect(find.text('移动端备忘录'), findsOneWidget);

        expect(tester.takeException(), isNull);
      } finally {
        controller.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'native WebDAV settings form renders without overflow on desktop and mobile',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final f = createTestController(
        allowWebDav: true,
        addTearDownDispose: false,
      );
      final controller = f.controller;
      await controller.initialize();
      controller.openSettings();

      try {
        await tester.pumpWidget(EMemoApp(controller: controller));
        await tester.pumpAndSettle();

        expect(find.text('坚果云 WebDAV 同步'), findsOneWidget);
        expect(find.text('保存并同步'), findsOneWidget);
        expect(find.text('测试连接'), findsOneWidget);
        expect(find.text('JSON 备份与迁移'), findsOneWidget);
        expect(find.text('系统通知'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Use a narrow surface to exercise the stacked form layout.
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(find.text('坚果云 WebDAV 同步'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        controller.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
