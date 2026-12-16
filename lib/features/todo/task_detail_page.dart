import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../state/app_scope.dart';
import 'widgets/task_detail_view.dart';

/// Full-screen task detail used on narrow/mobile layouts.
class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({super.key, required this.taskId});

  final String taskId;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context, listen: false);
    final page = Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: '返回（Esc）',
                    onPressed: () => controller.selectTask(null),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Text(
                    '任务详情',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: TaskDetailView(taskId: taskId)),
          ],
        ),
      ),
    );

    // Detail pages are rendered by the shell rather than pushed as routes, so
    // intercept Android's system back button to return to the task list.
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.selectTask(null);
      },
      child: page,
    );
  }
}
