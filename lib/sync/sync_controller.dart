import 'dart:async';

import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'network_mode.dart';

/// Runs the sync engine in the background and shows its status to the UI.
class SyncController extends Notifier<SyncStatus> {
  @override
  SyncStatus build() {
    final sync = ref.watch(fieldSyncProvider);
    final online = StreamController<bool>();
    ref.listen(
      networkModeProvider,
      (_, mode) => online.add(mode != NetworkMode.offline),
    );
    final statuses = sync.statusChanges.listen((status) => state = status);
    if (ref.watch(autoSyncProvider)) sync.start(online: online.stream);
    ref.onDispose(() {
      sync.stop();
      unawaited(statuses.cancel());
      unawaited(online.close());
    });
    return sync.status;
  }

  Future<SyncReport> syncNow() => ref.read(fieldSyncProvider).syncNow();
}
