import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'providers.dart';
import 'sync/network_simulator.dart';

class FieldLogApp extends ConsumerStatefulWidget {
  const FieldLogApp({
    super.key,
    this.router,
    this.themeMode = ThemeMode.system,
  });

  final GoRouter? router;
  final ThemeMode themeMode;

  @override
  ConsumerState<FieldLogApp> createState() => _FieldLogAppState();
}

class _FieldLogAppState extends ConsumerState<FieldLogApp> {
  late final GoRouter _router = widget.router ?? buildRouter();
  AppLifecycleListener? _lifecycle;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  @override
  void initState() {
    super.initState();
    if (!ref.read(autoSyncProvider)) return;
    // Start the scheduler.
    ref.read(syncControllerProvider);
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(syncControllerProvider.notifier).syncNow(),
    );
    if (!ref.read(isDemoProvider)) {
      // Real mode: follow the device's connectivity.
      _connectivity = Connectivity().onConnectivityChanged.listen((results) {
        final offline = results.every((r) => r == ConnectivityResult.none);
        ref
            .read(networkModeProvider.notifier)
            .set(offline ? NetworkMode.offline : NetworkMode.online);
      });
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _connectivity?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'FieldLog',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    themeMode: widget.themeMode,
    routerConfig: _router,
  );
}
