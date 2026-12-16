import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'features/shell/app_shell.dart';
import 'state/app_controller.dart';
import 'state/app_scope.dart';

class EMemoApp extends StatefulWidget {
  const EMemoApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<EMemoApp> createState() => _EMemoAppState();
}

class _EMemoAppState extends State<EMemoApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.handleAppResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      controller: widget.controller,
      child: MaterialApp(
        title: 'eMemo',
        debugShowCheckedModeBanner: false,
        theme: buildEMemoTheme(),
        home: const AppShell(),
      ),
    );
  }
}
