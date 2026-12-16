import 'package:flutter/widgets.dart';

import 'app_controller.dart';

/// Provides [AppController] to the widget tree and rebuilds dependants whenever
/// the controller notifies. Using an [InheritedNotifier] keeps the project free
/// of extra state-management dependencies while retaining predictable rebuilds.
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context, {bool listen = true}) {
    final AppController? controller;
    if (listen) {
      controller = context
          .dependOnInheritedWidgetOfExactType<AppScope>()
          ?.notifier;
    } else {
      controller = context.getInheritedWidgetOfExactType<AppScope>()?.notifier;
    }
    assert(controller != null, 'AppScope was not found in the widget tree.');
    return controller!;
  }
}
