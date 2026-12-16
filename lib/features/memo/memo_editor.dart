import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/date_format.dart';
import '../../core/theme.dart';
import '../../domain/models/memo.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../common/dialogs.dart';
import '../common/link_dialogs.dart';
import 'widgets/markdown_preview.dart';

class MemoEditorPage extends StatelessWidget {
  const MemoEditorPage({super.key, required this.memoId});
  final String memoId;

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
                    tooltip: '返回备忘录列表（Esc）',
                    onPressed: () => controller.selectMemo(null),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const Text(
                    '备忘录',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(child: MemoEditorView(memoId: memoId)),
          ],
        ),
      ),
    );

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return page;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.selectMemo(null);
      },
      child: page,
    );
  }
}

class MemoEditorView extends StatefulWidget {
  const MemoEditorView({super.key, required this.memoId});
  final String memoId;

  @override
  State<MemoEditorView> createState() => _MemoEditorViewState();
}

class _MemoEditorViewState extends State<MemoEditorView> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _bodyController = TextEditingController();
  final FocusNode _titleFocus = FocusNode(debugLabel: 'memo-title');
  final FocusNode _bodyFocus = FocusNode(debugLabel: 'memo-body');
  String? _loadedMemoId;
  bool _preview = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context, listen: false);
    final memo = controller.data.memoById(widget.memoId);
    if (memo == null) return;
    if (_loadedMemoId != memo.id) {
      _loadedMemoId = memo.id;
      _titleController.text = memo.title;
      _bodyController.text = memo.body;
      _preview = false;
    } else {
      if (!_titleFocus.hasFocus && _titleController.text != memo.title) {
        _titleController.text = memo.title;
      }
      if (!_bodyFocus.hasFocus && _bodyController.text != memo.body) {
        _bodyController.text = memo.body;
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _titleFocus.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  Future<void> _editCategory(
    BuildContext context,
    AppController controller,
    MemoModel memo,
  ) async {
    final result = await showDialog<_CategoryResult>(
      context: context,
      builder: (dialogContext) => _CategoryDialog(
        current: memo.category,
        existing: controller.allMemoCategories,
      ),
    );
    if (result == null || !mounted) return;
    controller.setMemoCategory(memo.id, result.value);
  }

  Future<void> _addTag(
    BuildContext context,
    AppController controller,
    MemoModel memo,
  ) async {
    final tag = await showTextInputDialog(
      context,
      title: '添加标签',
      hintText: '例如：资料、灵感、长期记忆',
      confirmText: '添加',
      maxLength: 24,
    );
    if (tag == null || !mounted) return;
    controller.addMemoTag(memo.id, tag);
  }

  Future<void> _deleteMemo(
    BuildContext context,
    AppController controller,
    MemoModel memo,
  ) async {
    final title = memo.title.trim().isEmpty ? '无标题备忘录' : memo.title.trim();
    final ok = await showConfirmDialog(
      context,
      title: '删除备忘录？',
      message: '将永久删除“$title”及其正文、标签、分类和任务关联。此操作无法撤销，且会同步到其他设备。',
      confirmText: '永久删除',
    );
    if (!ok || !mounted) return;
    controller.deleteMemo(memo.id);
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final memo = controller.data.memoById(widget.memoId);
    if (memo == null) return const SizedBox.shrink();

    final linkedTasks = controller.tasksForMemo(memo);
    final data = controller.data;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 12, 2),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _preview = !_preview),
                icon: Icon(
                  _preview ? Icons.edit_outlined : Icons.visibility_outlined,
                  size: 18,
                ),
                label: Text(_preview ? '编辑' : '预览'),
              ),
              const Spacer(),
              if (memo.isPinned)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Tooltip(
                    message: '已置顶',
                    child: Icon(
                      Icons.push_pin,
                      size: 17,
                      color: Color(0xFFD99000),
                    ),
                  ),
                ),
              IconButton(
                tooltip: memo.isPinned ? '取消置顶' : '置顶',
                onPressed: () => controller.toggleMemoPinned(memo.id),
                icon: Icon(
                  memo.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                  size: 20,
                  color: memo.isPinned ? const Color(0xFFD99000) : kMutedText,
                ),
              ),
              IconButton(
                tooltip: memo.isArchived ? '取消归档' : '归档',
                onPressed: () => controller.toggleMemoArchived(memo.id),
                icon: Icon(
                  memo.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                  size: 20,
                  color: memo.isArchived ? kAccent : kMutedText,
                ),
              ),
              IconButton(
                tooltip: '删除备忘录',
                onPressed: () => _deleteMemo(context, controller, memo),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: kDanger,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 2, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (memo.isArchived)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F4F7),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.archive_outlined,
                          size: 17,
                          color: kMutedText,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '这条备忘录已归档，可在“已归档”中找到，取消归档后会回到全部备忘录。',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: kMutedText,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: _titleController,
                  focusNode: _titleFocus,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                  maxLines: null,
                  onChanged: (value) =>
                      controller.updateMemoTitle(memo.id, value),
                  decoration: const InputDecoration(
                    hintText: '无标题备忘录',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 6),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        memo.category == null
                            ? Icons.folder_outlined
                            : Icons.folder_rounded,
                        size: 16,
                        color: memo.category == null ? kMutedText : kAccent,
                      ),
                      label: Text(memo.category ?? '设置分类'),
                      backgroundColor: memo.category == null
                          ? Colors.white
                          : kAccent.withValues(alpha: 0.08),
                      side: BorderSide(
                        color: memo.category == null
                            ? kCardBorder
                            : kAccent.withValues(alpha: 0.25),
                      ),
                      onPressed: () => _editCategory(context, controller, memo),
                    ),
                    for (final tag in memo.tags)
                      InputChip(
                        label: Text(tag),
                        onDeleted: () => controller.removeMemoTag(memo.id, tag),
                        deleteIcon: const Icon(Icons.close, size: 15),
                        backgroundColor: const Color(0xFFF4F1FB),
                        side: const BorderSide(color: Color(0x224E3A8A)),
                        labelStyle: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF4B3D7A),
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ActionChip(
                      avatar: const Icon(
                        Icons.add,
                        size: 16,
                        color: kMutedText,
                      ),
                      label: const Text('标签'),
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: kCardBorder),
                      onPressed: () => _addTag(context, controller, memo),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        '更新于 ${formatMemoTime(memo.updatedAt)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: kMutedText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 14),
                if (_preview)
                  MarkdownPreview(source: _bodyController.text)
                else
                  TextField(
                    controller: _bodyController,
                    focusNode: _bodyFocus,
                    minLines: 18,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    onChanged: (value) =>
                        controller.updateMemoBody(memo.id, value),
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.7,
                      color: Color(0xFF23272D),
                    ),
                    decoration: const InputDecoration(
                      hintText: '开始记录需要长期记住的内容…\n支持 Markdown 轻格式：# 标题、- 列表、**加粗**、`代码`、> 引用',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintStyle: TextStyle(height: 1.5),
                    ),
                  ),
                const SizedBox(height: 18),
                const Divider(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.link_rounded, size: 18, color: kMutedText),
                    const SizedBox(width: 7),
                    const Expanded(
                      child: Text(
                        '关联任务',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          showLinkTasksDialog(context, controller, memo.id),
                      icon: const Icon(Icons.add_link_rounded, size: 17),
                      label: const Text('关联'),
                    ),
                  ],
                ),
                if (linkedTasks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 2, bottom: 6),
                    child: Text(
                      '把相关的待办任务关联到这里，点击任务即可跳转查看。',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: kMutedText,
                        height: 1.45,
                      ),
                    ),
                  )
                else
                  for (final task in linkedTasks)
                    Container(
                      margin: const EdgeInsets.only(bottom: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFAFBFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: kCardBorder),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => controller.openTaskById(task.id),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          child: Row(
                            children: [
                              Icon(
                                task.isCompleted
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 20,
                                color: task.isCompleted ? kSuccess : kMutedText,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      task.title.trim().isEmpty
                                          ? '无标题任务'
                                          : task.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: task.isCompleted
                                            ? kMutedText
                                            : const Color(0xFF23272D),
                                        decoration: task.isCompleted
                                            ? TextDecoration.lineThrough
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      () {
                                        final list = data.listById(task.listId);
                                        final parts = <String>[
                                          if (list != null) list.name,
                                          if (task.dueDate != null)
                                            '截止 ${formatDueDate(task.dueDate)}',
                                        ];
                                        return parts.isEmpty
                                            ? '待办任务'
                                            : parts.join(' · ');
                                      }(),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: kMutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: '解除关联',
                                visualDensity: VisualDensity.compact,
                                iconSize: 18,
                                onPressed: () => controller.unlinkTaskFromMemo(
                                  memo.id,
                                  task.id,
                                ),
                                icon: const Icon(
                                  Icons.link_off_rounded,
                                  color: kMutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryResult {
  const _CategoryResult(this.value);
  final String? value;
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.current, required this.existing});
  final String? current;
  final List<String> existing;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.current ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('分类'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              maxLength: 40,
              decoration: const InputDecoration(
                hintText: '例如：工作、学习、生活资料',
                counterText: '',
              ),
              onSubmitted: (value) => Navigator.of(context).pop(
                _CategoryResult(value.trim().isEmpty ? null : value.trim()),
              ),
            ),
            if (widget.existing.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text(
                '已有分类',
                style: TextStyle(fontSize: 12, color: kMutedText),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (final category in widget.existing)
                    ActionChip(
                      label: Text(category),
                      onPressed: () =>
                          setState(() => _controller.text = category),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(const _CategoryResult(null)),
            child: const Text('清除分类'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            Navigator.of(context)
                .pop(_CategoryResult(text.isEmpty ? null : text));
          },
          child: const Text('保存'),
        ),
      ],
    );
  }
}
