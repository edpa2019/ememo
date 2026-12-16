import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/date_format.dart';
import '../../core/files/backup_file_service.dart';
import '../../core/storage/credential_store.dart';
import '../../core/theme.dart';
import '../../domain/backup_codec.dart';
import '../../domain/models/app_data.dart';
import '../../state/app_controller.dart';
import '../../state/app_scope.dart';
import '../common/dialogs.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final BackupFileService _files = BackupFileService();
  final TextEditingController _baseUrlController = TextEditingController();
  final TextEditingController _remotePathController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _formInitialized = false;
  bool _obscurePassword = true;
  bool _testingConnection = false;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_formInitialized) return;
    _formInitialized = true;
    final account = AppScope.of(context, listen: false).account;
    _baseUrlController.text = account?.baseUrl ?? kDefaultWebDavBaseUrl;
    _remotePathController.text =
        account?.remotePath ?? kDefaultWebDavRemotePath;
    _usernameController.text = account?.username ?? '';
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _remotePathController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  WebDavAccount _candidate(AppController controller) {
    final existing = controller.account;
    final typedPassword = _passwordController.text;
    final password = typedPassword.isEmpty
        ? (existing?.password ?? '')
        : typedPassword;
    return WebDavAccount(
      baseUrl: _baseUrlController.text.trim().isEmpty
          ? kDefaultWebDavBaseUrl
          : _baseUrlController.text.trim(),
      remotePath: _remotePathController.text.trim().isEmpty
          ? kDefaultWebDavRemotePath
          : _remotePathController.text.trim(),
      username: _usernameController.text.trim(),
      password: password,
    );
  }

  bool _validateAccount(WebDavAccount account) {
    if (!account.isConfigured) {
      _showSnack('请填写完整的服务器地址、远程路径、坚果云账号和应用密码。');
      return false;
    }
    return true;
  }

  Future<void> _saveAndSync(AppController controller) async {
    final candidate = _candidate(controller);
    if (!_validateAccount(candidate)) return;
    setState(() => _busy = true);
    await controller.saveWebDavAccount(candidate);
    if (!mounted) return;
    _passwordController.clear();
    final result = await controller.syncNow(manual: true);
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == null) {
      _showSnack('已保存坚果云配置。');
    } else {
      _showSnack(result.message);
    }
  }

  Future<void> _testConnection(AppController controller) async {
    final candidate = _candidate(controller);
    if (!_validateAccount(candidate)) return;
    setState(() => _testingConnection = true);
    final error = await controller.testWebDavConnection(candidate);
    if (!mounted) return;
    setState(() => _testingConnection = false);
    _showSnack(error ?? '连接成功：坚果云 WebDAV 可用，账号与应用密码验证通过。');
  }

  Future<void> _syncNow(AppController controller) async {
    final result = await controller.syncNow(manual: true);
    if (!mounted) return;
    _showSnack(result?.message ?? '尚未配置坚果云 WebDAV。');
  }

  Future<void> _disconnect(AppController controller) async {
    final ok = await showConfirmDialog(
      context,
      title: '清除坚果云授权？',
      message: '将仅清除本机保存的坚果云账号和应用密码，本地待办与备忘录数据不会删除。清除后将停止自动同步。',
      confirmText: '清除授权',
    );
    if (!ok || !mounted) return;
    await controller.clearWebDavAccount();
    if (!mounted) return;
    setState(() {
      _baseUrlController.text = kDefaultWebDavBaseUrl;
      _remotePathController.text = kDefaultWebDavRemotePath;
      _usernameController.clear();
      _passwordController.clear();
    });
    _showSnack('已清除坚果云授权，本地数据保持不变。');
  }

  Future<void> _exportBackup(AppController controller) async {
    try {
      final json = controller.buildBackupJson();
      final fileName = controller.suggestBackupFileName();
      final uri = await _files.saveBackup(fileName: fileName, json: json);
      if (uri != null) {
        _showSnack('已导出完整备份：$fileName');
      }
    } catch (error) {
      _showSnack('导出备份失败：$error');
    }
  }

  Future<void> _importBackup(
    AppController controller, {
    required bool restore,
  }) async {
    PickedTextFile? picked;
    try {
      picked = await _files.pickBackup();
    } catch (error) {
      _showSnack('选择备份文件失败：$error');
      return;
    }
    if (picked == null || !mounted) return;

    final AppData parsed;
    try {
      parsed = BackupCodec.decode(picked.content);
    } on FormatException catch (error) {
      _showSnack('无法导入：${error.message}');
      return;
    } catch (error) {
      _showSnack('无法解析备份文件：$error');
      return;
    }

    final listCount = parsed.lists.where((item) => !item.isDeleted).length;
    final taskCount = parsed.tasks.where((item) => !item.isDeleted).length;
    final memoCount = parsed.memos.where((item) => !item.isDeleted).length;
    final stats = '清单 $listCount 个、任务 $taskCount 项、备忘录 $memoCount 条';

    if (restore) {
      final ok = await showConfirmDialog(
        context,
        title: '从备份恢复并替换当前数据？',
        message:
            '备份“${picked.name}”包含$stats。\n\n确认后将整体替换当前设备的全部数据'
            '${controller.canSync ? '，并在下一次同步时覆盖坚果云同步文件（其他设备同步后会收到恢复后的数据）' : ''}。'
            '当前尚未备份的数据将无法恢复。',
        confirmText: '替换并恢复',
      );
      if (!ok || !mounted) return;
      await controller.restoreBackup(parsed);
      if (!mounted) return;
      _showSnack('已从备份恢复数据。');
      return;
    }

    final result = controller.importBackup(parsed);
    _showSnack(
      '导入合并完成：新增 ${result.added} 项，生成 ${result.conflicts} 个导入副本，跳过 ${result.skipped} 项已有数据。',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final data = controller.data;
    final activeLists = data.activeLists.length;
    final liveTasks = data.tasks
        .where((task) => !task.isDeleted && data.listById(task.listId) != null)
        .toList();
    final activeTaskCount = liveTasks.where((task) => !task.isCompleted).length;
    final completedTaskCount = liveTasks
        .where((task) => task.isCompleted)
        .length;
    final memoCount = data.memos.where((memo) => !memo.isDeleted).length;

    return ColoredBox(
      color: kPageBackground,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (MediaQuery.sizeOf(context).width < 1000) ...[
                      IconButton(
                        tooltip: '打开导航',
                        onPressed: () => Scaffold.of(context).openDrawer(),
                        icon: const Icon(Icons.menu),
                      ),
                      const SizedBox(width: 2),
                    ],
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '设置与备份',
                            style: TextStyle(
                              fontSize: 25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '坚果云 WebDAV 同步、系统通知、JSON 备份迁移与本地数据统计。',
                            style: TextStyle(fontSize: 13, color: kMutedText),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                if (controller.loadWarning != null) ...[
                  _NoticeBanner(
                    icon: Icons.warning_amber_rounded,
                    color: kWarning,
                    message: controller.loadWarning!,
                  ),
                  const SizedBox(height: 10),
                ],
                if (controller.dataNotice.isNotEmpty) ...[
                  _NoticeBanner(
                    icon: Icons.error_outline_rounded,
                    color: kDanger,
                    message: controller.dataNotice,
                    onDismiss: controller.clearDataNotice,
                  ),
                  const SizedBox(height: 10),
                ],
                if (!controller.allowWebDav)
                  _SettingsCard(
                    icon: Icons.language_rounded,
                    title: '浏览器轻量版',
                    subtitle: 'Web 端能力说明',
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _InfoLine(
                          icon: Icons.storage_outlined,
                          text: '待办、备忘录、标签与分类保存在当前浏览器本地，不会自动上传到坚果云。',
                        ),
                        _InfoLine(
                          icon: Icons.notifications_off_outlined,
                          text: 'Web 端不发送到期通知，但提醒时间会正常保存并展示。',
                        ),
                        _InfoLine(
                          icon: Icons.backup_outlined,
                          text: '清理浏览器数据可能导致内容丢失。请定期导出完整 JSON 备份，在 Windows 或 Android 端通过“导入并合并”或“恢复备份”迁移。',
                        ),
                      ],
                    ),
                  )
                else
                  _SettingsCard(
                    icon: Icons.cloud_outlined,
                    title: '坚果云 WebDAV 同步',
                    subtitle: 'Windows / Android 自动同步同一份数据文件',
                    trailing: _SyncBadge(controller: controller),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _InfoLine(
                          icon: Icons.lock_outline_rounded,
                          text: '账号仅在当前设备安全存储（Windows 凭据管理器 / Android Keystore）。请填写坚果云“第三方应用密码”，不是网页登录密码。',
                        ),
                        const _InfoLine(
                          icon: Icons.sync_rounded,
                          text: '修改后会自动同步；同一记录在多端被同时修改时保留较新版本并生成“冲突副本”，删除操作不会被其他设备恢复。',
                        ),
                        const SizedBox(height: 12),
                        _FieldBlock(
                          label: '服务器地址',
                          child: TextField(
                            controller: _baseUrlController,
                            decoration: const InputDecoration(
                              hintText: kDefaultWebDavBaseUrl,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _FieldBlock(
                          label: '远程文件路径',
                          child: TextField(
                            controller: _remotePathController,
                            decoration: const InputDecoration(
                              hintText: kDefaultWebDavRemotePath,
                              helperText: '相对于服务器地址，目录会自动创建',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _FieldBlock(
                          label: '坚果云账号（邮箱）',
                          child: TextField(
                            controller: _usernameController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.username],
                            decoration: const InputDecoration(
                              hintText: 'name@example.com',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _FieldBlock(
                          label: '应用密码',
                          child: TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofillHints: const [AutofillHints.password],
                            decoration: InputDecoration(
                              hintText:
                                  (controller.account?.password.isNotEmpty ??
                                      false)
                                  ? '已保存，留空表示不修改'
                                  : '在坚果云安全设置中生成的应用密码',
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 19,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: _busy || _testingConnection
                                  ? null
                                  : () => _saveAndSync(controller),
                              icon: _busy
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.cloud_upload_outlined,
                                      size: 18,
                                    ),
                              label: const Text('保存并同步'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy || _testingConnection
                                  ? null
                                  : () => _testConnection(controller),
                              icon: _testingConnection
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.wifi_tethering_rounded,
                                      size: 18,
                                    ),
                              label: const Text('测试连接'),
                            ),
                            if (controller.canSync)
                              TextButton.icon(
                                onPressed: controller.isSyncing
                                    ? null
                                    : () => _syncNow(controller),
                                icon: controller.isSyncing
                                    ? const SizedBox(
                                        width: 15,
                                        height: 15,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.sync_rounded, size: 18),
                                label: Text(
                                  controller.isSyncing ? '同步中…' : '立即同步',
                                ),
                              ),
                            if (controller.account != null)
                              TextButton.icon(
                                onPressed: () => _disconnect(controller),
                                style: TextButton.styleFrom(
                                  foregroundColor: kDanger,
                                ),
                                icon: const Icon(
                                  Icons.link_off_rounded,
                                  size: 18,
                                ),
                                label: const Text('清除授权'),
                              ),
                          ],
                        ),
                        if (controller.canSync &&
                            controller.syncMessage.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _SyncMessageRow(controller: controller),
                        ],
                      ],
                    ),
                  ),
                if (controller.allowWebDav) ...[
                  const SizedBox(height: 14),
                  _SettingsCard(
                    icon: Icons.notifications_active_outlined,
                    title: '系统通知',
                    subtitle: 'Windows / Android 本地提醒',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _InfoLine(
                          icon: Icons.notifications_none_rounded,
                          text: 'Windows 与 Android 版到点发送系统本地通知，点击通知可打开对应任务。Web 端不触发提醒，仅展示提醒时间。',
                        ),
                        const _InfoLine(
                          icon: Icons.schedule_rounded,
                          text: 'Android 需要通知权限；精确到点还需要“精确闹钟”权限，部分厂商的省电策略也可能延迟后台提醒。',
                        ),
                        if (controller.reminderWarning.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          _NoticeBanner(
                            icon: Icons.warning_amber_rounded,
                            color: kWarning,
                            message: controller.reminderWarning,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                await controller
                                    .requestNotificationPermission();
                                _showSnack('已请求通知权限；若系统已授权则不会重复弹窗。');
                              },
                              icon: const Icon(
                                Icons.notifications_outlined,
                                size: 18,
                              ),
                              label: const Text('请求通知权限'),
                            ),
                            if (!kIsWeb &&
                                defaultTargetPlatform == TargetPlatform.android)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  await controller
                                      .requestExactAlarmPermission();
                                  _showSnack('已打开精确闹钟授权流程并刷新提醒计划。');
                                },
                                icon: const Icon(
                                  Icons.alarm_on_outlined,
                                  size: 18,
                                ),
                                label: const Text('允许精确闹钟'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '系统通知计划：${controller.data.tasks.where((task) => !task.isDeleted && !task.isCompleted && task.reminderAt != null).length} 条带提醒的未完成任务。',
                          style: const TextStyle(
                            fontSize: 12,
                            color: kMutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _SettingsCard(
                  icon: Icons.backup_outlined,
                  title: 'JSON 备份与迁移',
                  subtitle: '完整备份格式，可跨设备迁移与恢复',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _InfoLine(
                        icon: Icons.description_outlined,
                        text: '备份包含全部清单、任务、子步骤、重复规则、提醒时间、备忘录、标签/分类、任务关联以及删除标记，并带有格式版本号。',
                      ),
                      const _InfoLine(
                        icon: Icons.merge_type_rounded,
                        text: '导入并合并会保留现有数据：相同 ID 但内容不同时生成“导入副本”，不会覆盖本地记录。',
                      ),
                      const _InfoLine(
                        icon: Icons.settings_backup_restore_rounded,
                        text: '恢复备份会整体替换当前数据并二次确认；若已配置坚果云，下一次同步会用恢复后的数据覆盖云端文件。',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => _exportBackup(controller),
                            icon: const Icon(
                              Icons.file_download_outlined,
                              size: 18,
                            ),
                            label: const Text('导出完整备份'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _importBackup(controller, restore: false),
                            icon: const Icon(
                              Icons.playlist_add_rounded,
                              size: 18,
                            ),
                            label: const Text('导入并合并'),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: kDanger,
                            ),
                            onPressed: () =>
                                _importBackup(controller, restore: true),
                            icon: const Icon(Icons.restore_rounded, size: 18),
                            label: const Text('从备份恢复（替换）'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _SettingsCard(
                  icon: Icons.analytics_outlined,
                  title: '本地数据',
                  subtitle:
                      'eMemo 1.0.0 · 数据结构 v${AppData.currentSchemaVersion}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _StatTile(label: '清单', value: '$activeLists'),
                          _StatTile(label: '未完成任务', value: '$activeTaskCount'),
                          _StatTile(
                            label: '已完成任务',
                            value: '$completedTaskCount',
                          ),
                          _StatTile(label: '备忘录', value: '$memoCount'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '后续版本计划为 Microsoft To Do 提供基于 Microsoft Graph API 的官方互通；当前请使用 eMemo JSON 备份迁移数据。',
                        style: TextStyle(
                          fontSize: 12,
                          color: kMutedText,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: kAccent.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 21, color: kAccent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: kMutedText),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: kMutedText),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF4A5260),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldBlock extends StatelessWidget {
  const _FieldBlock({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: kMutedText,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.color,
    required this.message,
    this.onDismiss,
  });
  final IconData icon;
  final Color color;
  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: color, height: 1.45),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              tooltip: '关闭提示',
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              onPressed: onDismiss,
              icon: Icon(Icons.close, color: color),
            ),
        ],
      ),
    );
  }
}

class _SyncBadge extends StatelessWidget {
  const _SyncBadge({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    if (!controller.canSync) {
      color = kMutedText;
      label = '未配置';
    } else if (controller.isSyncing) {
      color = kAccent;
      label = '同步中';
    } else {
      switch (controller.syncStatus) {
        case SyncStatus.success:
          color = kSuccess;
          label = '已同步';
        case SyncStatus.error:
          color = kDanger;
          label = '同步失败';
        case SyncStatus.idle:
        case SyncStatus.syncing:
        case SyncStatus.notConfigured:
          color = kMutedText;
          label = '等待同步';
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncMessageRow extends StatelessWidget {
  const _SyncMessageRow({required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final error = controller.syncStatus == SyncStatus.error;
    final color = error ? kDanger : kMutedText;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            error
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 16,
            color: color,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            [
              controller.syncMessage,
              if (controller.lastSyncAt != null && !error)
                '最近同步：${formatMemoTime(controller.lastSyncAt!)}',
            ].where((part) => part.isNotEmpty).join(' · '),
            style: TextStyle(fontSize: 12.5, color: color, height: 1.45),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 128),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w700,
              color: kAccent,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: kMutedText)),
        ],
      ),
    );
  }
}
