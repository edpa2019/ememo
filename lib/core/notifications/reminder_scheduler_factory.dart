import 'reminder_scheduler.dart';
import 'reminder_scheduler_stub.dart'
    if (dart.library.io) 'reminder_scheduler_io.dart'
    as platform;

ReminderScheduler createReminderScheduler() =>
    platform.createReminderScheduler();
