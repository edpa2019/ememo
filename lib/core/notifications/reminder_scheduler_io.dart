import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/task.dart';
import 'reminder_scheduler.dart';

ReminderScheduler createReminderScheduler() => IoReminderScheduler();

class IoReminderScheduler implements ReminderScheduler {
  IoReminderScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'eMemo_task_reminders';
  static const String _channelName = '任务提醒';
  static const String _channelDescription = '待办任务的到期提醒';

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<String> _taps = StreamController<String>.broadcast();

  bool _initialized = false;
  bool _exactAlarmsAvailable = false;
  bool _timezoneReady = false;

  @override
  Stream<String> get notificationTaps => _taps.stream;

  bool get _isSupportedMobileOrDesktop =>
      Platform.isAndroid || Platform.isWindows;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    // The delivery targets are Windows and Android. On other IO platforms
    // (for example a macOS development shell) reminders are intentionally no-op
    // rather than crashing the app with missing platform settings.
    if (!_isSupportedMobileOrDesktop) {
      _initialized = true;
      return;
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
      windows: WindowsInitializationSettings(
        appName: 'eMemo',
        appUserModelId: 'com.ememo.ememo',
        guid: '7e982b9c-3d4a-4f57-9a81-4c2f5f6a1b23',
        groupName: 'eMemo',
      ),
    );

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleResponse,
    );
    _initialized = true;

    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
        ),
      );
      await _safeRequestAndroidNotifications(android);
      await _refreshExactAlarmAvailability(android);
    }

    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      final payload = launch?.notificationResponse?.payload;
      if (payload != null && payload.isNotEmpty) {
        scheduleMicrotask(() => _emitTap(payload));
      }
    }
  }

  void _handleResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      _emitTap(payload);
    }
  }

  void _emitTap(String taskId) {
    if (!_taps.isClosed) _taps.add(taskId);
  }

  Future<void> _safeRequestAndroidNotifications(
    AndroidFlutterLocalNotificationsPlugin? android,
  ) async {
    try {
      await android?.requestNotificationsPermission();
    } catch (_) {
      // A rejected or unavailable permission request must not prevent the app
      // from initialising; scheduled notifications simply stay silent.
    }
  }

  Future<void> _refreshExactAlarmAvailability(
    AndroidFlutterLocalNotificationsPlugin? android,
  ) async {
    if (!Platform.isAndroid) {
      _exactAlarmsAvailable = true;
      return;
    }
    try {
      _exactAlarmsAvailable =
          await android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      _exactAlarmsAvailable = false;
    }
  }

  Future<void> _ensureTimezone() async {
    if (_timezoneReady) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Keep the timezone package default (UTC) as a last resort. FlutterTimezone
      // is expected to work on both Windows and Android.
    }
    _timezoneReady = true;
  }

  @override
  Future<void> reschedule(List<TaskModel> tasks) async {
    if (!_initialized || !_isSupportedMobileOrDesktop) return;
    await _ensureTimezone();
    final android = Platform.isAndroid
        ? _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
        : null;
    if (Platform.isAndroid) {
      await _refreshExactAlarmAvailability(android);
    }
    // Rebuild the whole schedule so edits, deletions and completions cannot
    // leave orphaned notifications behind.
    await _plugin.cancelAll();

    final now = DateTime.now();
    final schedulable =
        tasks
            .where(
              (task) =>
                  !task.isDeleted &&
                  !task.isCompleted &&
                  task.reminderAt != null &&
                  task.reminderAt!.isAfter(now),
            )
            .toList()
          ..sort((a, b) => a.reminderAt!.compareTo(b.reminderAt!));

    for (final task in schedulable) {
      await _scheduleTask(task, exactAlarmsAvailable: _exactAlarmsAvailable);
    }
  }

  Future<void> _scheduleTask(
    TaskModel task, {
    required bool exactAlarmsAvailable,
  }) async {
    final reminder = task.reminderAt;
    if (reminder == null) return;
    final title = task.title.trim().isEmpty ? '待办提醒' : task.title.trim();
    final body = _notificationBody(task);
    final scheduled = tz.TZDateTime.from(reminder.toLocal(), tz.local);
    final id = _stableId(task.id);

    Future<void> attempt(AndroidScheduleMode mode) {
      return _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduled,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_notification',
            category: AndroidNotificationCategory.reminder,
          ),
          windows: WindowsNotificationDetails(),
        ),
        androidScheduleMode: mode,
        payload: task.id,
      );
    }

    try {
      await attempt(
        exactAlarmsAvailable
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } on ArgumentError catch (_) {
      // Windows throws if the time slipped into the past between filtering and
      // scheduling; skipping that one is safer than failing the whole batch.
    } catch (_) {
      if (Platform.isAndroid && exactAlarmsAvailable) {
        try {
          await attempt(AndroidScheduleMode.inexactAllowWhileIdle);
        } catch (_) {
          // One malformed reminder must not block the remaining tasks.
        }
      }
    }
  }

  String _notificationBody(TaskModel task) {
    final note = task.notes.trim().split('\n').first.trim();
    if (note.isNotEmpty) {
      return note.length > 120 ? '${note.substring(0, 120)}…' : note;
    }
    if (task.dueDate != null) {
      final due = task.dueDate!;
      return '截止日期：${due.month}月${due.day}日';
    }
    return '点击查看任务';
  }

  static int _stableId(String value) {
    // FNV-1a 32-bit, masked to a positive signed 32-bit int for Android.
    var hash = 0x811c9dc5;
    for (final code in value.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return math.min(hash & 0x7fffffff, 0x7fffffff);
  }

  @override
  Future<void> requestNotificationPermission() async {
    if (!Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await _safeRequestAndroidNotifications(android);
  }

  @override
  Future<void> requestExactAlarmPermission() async {
    if (!Platform.isAndroid) return;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await android?.requestExactAlarmsPermission();
    } finally {
      await _refreshExactAlarmAvailability(android);
    }
  }

  @override
  Future<void> dispose() async {
    _initialized = false;
    if (!_taps.isClosed) await _taps.close();
  }
}
