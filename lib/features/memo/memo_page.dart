import 'package:flutter/material.dart';

import '../../core/date_format.dart';
import '../../core/theme.dart';
import '../../domain/models/memo.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import 'memo_editor.dart';

class MemoPage extends StatefulWidget {
  const MemoPage({super.key, required this.wide});
  final bool wide;

  @override
  State<MemoPage> createState() => _MemoPageState();
}

class _MemoPageState extends State<MemoPage> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'memo-search');
  AppController? _listenedController;
  MemoFilter? _lastFilter;
  String _query = '';
  String? _selectedTag;
  String? _selectedCategory;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.of(context, listen: false);
    if (!identical(controller, _listenedController)) {
      _listenedController?.focusSearchTick.removeListener(
        _onSearchFocusRequest,
      );
      _listenedController = controller;
      controller.focusSearchTick.addListener(_onSearchFocusRequest);
    }
    if (_lastFilter != controller.memoFilter) {
      _lastFilter = controller.memoFilter;
      _searchController.clear();
      _query = '';
      _selectedTag = null;
      _selectedCategory = null;
    }
  }

  @override
  void dispose() {
    _listenedController?.focusSearchTick.removeListener(_onSearchFocusRequest);
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchFocusRequest() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final filter = controller.memoFilter;
    final tags = controller.allMemoTags;
    final categories = controller.allMemoCategories;
    final effectiveTag = _selectedTag != null && tags.contains(_selectedTag)
        ? _selectedTag
        : null;
    final effectiveCategory =
        _selectedCategory != null && categories.contains(_selectedCategory)
        ? _selectedCategory
        : null;
    final memos = controller.visibleMemos(
      filter: filter,
      tag: effectiveTag,
      category: effectiveCategory,
      query: _query,
    );

    final listPane = _buildListPane(
      context,
      controller,
      filter: filter,
      memos: memos,
      tags: tags,
      categories: categories,
      effectiveTag: effectiveTag,
      effectiveCategory: effectiveCategory,
    );

    if (!widget.wide) {
      return ColoredBox(color: Colors.white, child: listPane);
    }

    final selected = controller.selectedMemo;
    return ColoredBox(
      color: Colors.white,
      child: Row(
        children: [
          SizedBox(
            width: 352,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: Color(0xFFFCFCFD),
                border: Border(right: BorderSide(color: kCardBorder)),
              ),
              child: listPane,
            ),
          ),
          Expanded(
            child: selected == null
                ? _MemoEmptyState(onCreate: () => controller.createMemo())
                : MemoEditorView(
                    key: ValueKey<String>(selected.id),
                    memoId: selected.id,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildListPane(
    BuildContext context,
    AppController controller, {
    required MemoFilter filter,
    required List<MemoModel> memos,
    required List<String> tags,
    required List<String> categories,
    required String? effectiveTag,
    required String? effectiveCategory,
  }) {
    final hasFilters =
        effectiveTag != null ||
        effectiveCategory != null ||
        _query.trim().isNotEmpty;
    final filterTitle = switch (filter) {
      MemoFilter.all => '全部备忘录',
      MemoFilter.pinned => '已置顶',
      MemoFilter.archived => '已归档',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 12, 10),
          child: Row(
            children: [
              if (!widget.wide)
                IconButton(
                  tooltip: '打开导航',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      filter == MemoFilter.all ? '备忘录' : filterTitle,
                      style: const TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '长期记忆 · 标签分类 · 全文搜索',
                      style: TextStyle(fontSize: 12, color: kMutedText),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: () => controller.createMemo(),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: '搜索标题和正文',
              prefixIcon: const Icon(Icons.search, size: 20),
              fillColor: Colors.white,
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      tooltip: '清除搜索',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close, size: 18),
                    )
                  : null,
            ),
          ),
        ),
        if (categories.isNotEmpty || tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (categories.isNotEmpty)
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: kCardBorder),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: effectiveCategory,
                        isDense: true,
                        icon: const Icon(Icons.expand_more, size: 18),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF23272D),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('全部分类'),
                          ),
                          for (final category in categories)
                            DropdownMenuItem<String?>(
                              value: category,
                              child: Text(category),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _selectedCategory = value),
                      ),
                    ),
                  ),
                for (final tag in tags)
                  FilterChip(
                    label: Text(tag),
                    selected: effectiveTag == tag,
                    onSelected: (selected) {
                      setState(() => _selectedTag = selected ? tag : null);
                    },
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    showCheckmark: false,
                    selectedColor: const Color(0xFFEDE7F8),
                    backgroundColor: Colors.white,
                    side: BorderSide(
                      color: effectiveTag == tag
                          ? const Color(0xFFB7A4DD)
                          : kCardBorder,
                    ),
                    labelStyle: const TextStyle(fontSize: 12),
                  ),
                if (hasFilters)
                  TextButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                        _selectedTag = null;
                        _selectedCategory = null;
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Text('清除筛选', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
          child: Text(
            '${memos.length} 条${hasFilters ? '匹配结果' : ''}',
            style: const TextStyle(fontSize: 11.5, color: kMutedText),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: memos.isEmpty
              ? _MemoListEmpty(
                  filter: filter,
                  hasFilters: hasFilters,
                  onCreate: () => controller.createMemo(),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 18),
                  itemCount: memos.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemBuilder: (context, index) {
                    final memo = memos[index];
                    return _MemoCard(
                      memo: memo,
                      selected: controller.selectedMemoId == memo.id,
                      onTap: () => controller.selectMemo(memo.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MemoCard extends StatelessWidget {
  const _MemoCard({
    required this.memo,
    required this.selected,
    required this.onTap,
  });
  final MemoModel memo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = memo.title.trim().isEmpty ? '无标题备忘录' : memo.title.trim();
    final flatBody = memo.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    final visibleTags = memo.tags.take(3).toList(growable: false);
    final hiddenTagCount = memo.tags.length - visibleTags.length;

    return Material(
      color: selected ? kAccent.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? kAccent.withValues(alpha: 0.28)
                  : Colors.transparent,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: memo.title.trim().isEmpty
                            ? kMutedText
                            : const Color(0xFF1F2328),
                      ),
                    ),
                  ),
                  if (memo.isPinned)
                    const Padding(
                      padding: EdgeInsets.only(left: 6, top: 1),
                      child: Icon(
                        Icons.push_pin,
                        size: 14,
                        color: Color(0xFFD99000),
                      ),
                    ),
                  if (memo.isArchived)
                    const Padding(
                      padding: EdgeInsets.only(left: 6, top: 1),
                      child: Icon(
                        Icons.archive_outlined,
                        size: 15,
                        color: kMutedText,
                      ),
                    ),
                ],
              ),
              if (flatBody.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  flatBody,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: kMutedText,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 7,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (memo.category != null)
                    _MemoMeta(
                      icon: Icons.folder_outlined,
                      label: memo.category!,
                    ),
                  for (final tag in visibleTags)
                    _MemoMeta(icon: Icons.sell_outlined, label: tag),
                  if (hiddenTagCount > 0)
                    Text(
                      '+$hiddenTagCount',
                      style: const TextStyle(fontSize: 11, color: kMutedText),
                    ),
                  Text(
                    formatMemoTime(memo.updatedAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF858B95),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MemoMeta extends StatelessWidget {
  const _MemoMeta({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: kMutedText),
        const SizedBox(width: 3),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 110),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: kMutedText),
          ),
        ),
      ],
    );
  }
}

class _MemoListEmpty extends StatelessWidget {
  const _MemoListEmpty({
    required this.filter,
    required this.hasFilters,
    required this.onCreate,
  });
  final MemoFilter filter;
  final bool hasFilters;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final title = hasFilters
        ? '没有匹配的备忘录'
        : switch (filter) {
            MemoFilter.all => '还没有备忘录',
            MemoFilter.pinned => '还没有置顶备忘录',
            MemoFilter.archived => '没有已归档的备忘录',
          };
    final hint = hasFilters
        ? '试试更短的关键词，或清除标签与分类筛选。'
        : switch (filter) {
            MemoFilter.all => '点击“新建”记录需要长期记住的内容。',
            MemoFilter.pinned => '在备忘录编辑器里点击图钉即可置顶。',
            MemoFilter.archived => '归档后的备忘录会保留在这里，随时可以恢复。',
          };
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: const BoxDecoration(
                color: Color(0xFFF2F4F8),
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasFilters
                    ? Icons.search_off_rounded
                    : Icons.sticky_note_2_outlined,
                size: 30,
                color: kAccent.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: kMutedText,
                height: 1.5,
              ),
            ),
            if (!hasFilters && filter == MemoFilter.all) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建备忘录'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MemoEmptyState extends StatelessWidget {
  const _MemoEmptyState({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7E3),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(
                Icons.sticky_note_2_outlined,
                size: 38,
                color: Color(0xFFC48A00),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              '选择或新建一条备忘录',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: const Text(
                '把需要长期记住的资料、想法和背景记录在这里，支持标签、分类、Markdown 预览以及与待办任务互相关联。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: kMutedText, height: 1.55),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('新建备忘录'),
            ),
          ],
        ),
      ),
    );
  }
}
