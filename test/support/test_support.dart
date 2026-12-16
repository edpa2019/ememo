import 'package:ememo/core/notifications/reminder_scheduler.dart';
import 'package:ememo/core/storage/credential_store.dart';
import 'package:ememo/core/storage/key_value_store.dart';
import 'package:ememo/domain/models/task.dart';
import 'package:ememo/state/app_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class TestClock {
  TestClock(this.value);
  DateTime value;
  DateTime call() => value;
}

class RecordingReminders extends NoopReminderScheduler {
  List<TaskModel> latest = const <TaskModel>[];
  int rescheduleCalls = 0;

  @override
  Future<void> reschedule(List<TaskModel> tasks) async {
    latest = List<TaskModel>.of(tasks);
    rescheduleCalls++;
  }
}

typedef TestControllerBundle = ({
  AppController controller,
  MemoryKeyValueStore store,
  TestClock clock,
  RecordingReminders reminders,
});

TestControllerBundle createTestController({
  MemoryKeyValueStore? store,
  DateTime? now,
  RecordingReminders? reminders,
  CredentialStore? credentialStore,
  bool allowWebDav = false,
  SyncServiceFactory? syncServiceFactory,
  bool addTearDownDispose = true,
}) {
  final resolvedStore = store ?? MemoryKeyValueStore();
  final clock = TestClock(now ?? DateTime(2026, 1, 5, 9));
  final resolvedReminders = reminders ?? RecordingReminders();
  final controller = AppController(
    store: resolvedStore,
    credentialStore: credentialStore ?? MemoryCredentialStore(),
    reminders: resolvedReminders,
    clock: clock.call,
    allowWebDav: allowWebDav,
    syncServiceFactory: syncServiceFactory,
  );
  if (addTearDownDispose) {
    addTearDown(controller.dispose);
  }
  return (
    controller: controller,
    store: resolvedStore,
    clock: clock,
    reminders: resolvedReminders,
  );
}
