import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/notifications/reminder_scheduler_factory.dart';
import 'core/storage/credential_store.dart';
import 'core/storage/key_value_store.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final KeyValueStore store;
  try {
    store = await SharedPreferencesStore.open();
  } catch (error) {
    // Keep the app usable even if platform preferences fail to open. The
    // controller exposes storage errors in Settings.
    debugPrint('eMemo: falling back to in-memory storage: $error');
    final fallback = MemoryKeyValueStore();
    final controller = AppController(
      store: fallback,
      credentialStore: MemoryCredentialStore(),
      reminders: createReminderScheduler(),
      allowWebDav: !kIsWeb,
    );
    await controller.initialize();
    runApp(EMemoApp(controller: controller));
    return;
  }

  final controller = AppController(
    store: store,
    credentialStore: kIsWeb ? MemoryCredentialStore() : SecureCredentialStore(),
    reminders: createReminderScheduler(),
    allowWebDav: !kIsWeb,
  );
  await controller.initialize();
  runApp(EMemoApp(controller: controller));
}
