import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = '删除',
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Text(message, style: const TextStyle(height: 1.5)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: kDanger)
              : null,
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String? initialValue,
  String hintText = '',
  String confirmText = '确定',
  String? helperText,
  int maxLines = 1,
  int? maxLength,
  bool trimResult = true,
}) async {
  final controller = TextEditingController(text: initialValue ?? '');
  controller.selection = TextSelection.collapsed(
    offset: controller.text.length,
  );
  String? errorText;

  final result = await showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setState) {
          void submit() {
            final value = trimResult ? controller.text.trim() : controller.text;
            if (value.isEmpty) {
              setState(() => errorText = '请输入内容');
              return;
            }
            Navigator.of(dialogContext).pop(value);
          }

          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 420,
              child: TextField(
                controller: controller,
                autofocus: true,
                maxLines: maxLines,
                maxLength: maxLength,
                textInputAction: maxLines == 1
                    ? TextInputAction.done
                    : TextInputAction.newline,
                onSubmitted: maxLines == 1 ? (_) => submit() : null,
                decoration: InputDecoration(
                  hintText: hintText,
                  helperText: helperText,
                  errorText: errorText,
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('取消'),
              ),
              FilledButton(onPressed: submit, child: Text(confirmText)),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
  return result;
}

Future<String?> showMoveToListDialog(
  BuildContext context, {
  String title = '移动到清单',
  String? currentListId,
}) async {
  final app = AppScope.of(context, listen: false);
  final lists = app.data.activeLists;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: lists.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('还没有清单，请先在侧边栏新建一个清单。'),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final list in lists)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        leading: CircleAvatar(
                          radius: 6,
                          backgroundColor: listColor(list.colorValue),
                        ),
                        title: Text(
                          list.name,
                          style: TextStyle(
                            color: currentListId == list.id
                                ? Theme.of(dialogContext).disabledColor
                                : null,
                          ),
                        ),
                        subtitle: currentListId == list.id
                            ? const Text('当前清单')
                            : null,
                        onTap: currentListId == list.id
                            ? null
                            : () => Navigator.of(dialogContext).pop(list.id),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      );
    },
  );
}
