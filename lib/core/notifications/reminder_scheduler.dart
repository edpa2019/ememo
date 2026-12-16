import '../../domain/models/task.dart';

/// Platform abstraction for task reminders.
abstract class ReminderScheduler {
  /// Emits a task id when the user taps a notification (including cold start).
  Stream<String> get notificationTaps;

  Future<void> initialize();

  /// Replaces all pending notifications with the given tasks. Implementations
  /// must ignore completed tasks, tombstoned tasks and past reminders.
  Future<void> reschedule(List<TaskModel> tasks);

  /// Requests the platform's notification permission (Android 13+).
  Future<void> requestNotificationPermission();

  /// Opens the platform flow for exact-alarm access where applicable.
  Future<void> requestExactAlarmPermission();

  Future<void> dispose();
}

/// No-op implementation used by the Web edition and unit tests.
class NoopReminderScheduler implements ReminderScheduler {
  @override
  Stream<String> get notificationTaps => const Stream<String>.empty();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> reschedule(List<TaskModel> tasks) async {}

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<void> requestExactAlarmPermission() async {}

  @override
  Future<void> dispose() async {}
}
