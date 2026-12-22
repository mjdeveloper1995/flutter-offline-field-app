import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'network_simulator.dart';
import 'sync_engine.dart';

class SyncStatus {
  const SyncStatus({this.syncing = false, this.lastSyncAt, this.lastReport});

  final bool syncing;
  final DateTime? lastSyncAt;
  final SyncReport? lastReport;

  SyncStatus copyWith({
    bool? syncing,
    DateTime? lastSyncAt,
    SyncReport? lastReport,
  }) => SyncStatus(
    syncing: syncing ?? this.syncing,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    lastReport: lastReport ?? this.lastReport,
  );
}

/// Decides *when* to sync. The engine decides *how*.
///
/// Triggers: a local edit (debounced), the network coming back, the app
/// coming to the foreground, the next scheduled retry, and a slow
/// periodic pull for changes made by others.
class SyncController extends Notifier<SyncStatus> {
  Timer? _debounce;
  Timer? _retry;
  Timer? _periodic;

  static const debounce = Duration(milliseconds: 800);
  static const pollEvery = Duration(seconds: 30);

  @override
  SyncStatus build() {
    if (!ref.watch(autoSyncProvider)) return const SyncStatus();

    final repo = ref.watch(jobRepositoryProvider);
    final outboxSub = repo.watchOutbox().listen((entries) {
      if (entries.any((e) => e.state == 'pending' && e.attempts == 0)) {
        _schedule(debounce);
      }
    });
    final uploadSub = repo.watchUploads().listen((ups) {
      if (ups.any((u) => u.state == 'pending' && u.attempts == 0)) {
        _schedule(debounce);
      }
    });
    ref.listen(networkModeProvider, (prev, next) {
      if (next != NetworkMode.offline && prev == NetworkMode.offline) syncNow();
    });
    _periodic = Timer.periodic(pollEvery, (_) => syncNow());
    Future.microtask(syncNow);

    ref.onDispose(() {
      outboxSub.cancel();
      uploadSub.cancel();
      _debounce?.cancel();
      _retry?.cancel();
      _periodic?.cancel();
    });
    return const SyncStatus();
  }

  void _schedule(Duration delay) {
    _debounce?.cancel();
    _debounce = Timer(delay, syncNow);
  }

  Future<SyncReport> syncNow() async {
    final engine = ref.read(syncEngineProvider);
    state = state.copyWith(syncing: true);
    try {
      final report = await engine.run();
      if (!ref.mounted) return report;
      state = SyncStatus(
        syncing: false,
        lastSyncAt: report.offline
            ? state.lastSyncAt
            : ref.read(clockProvider)(),
        lastReport: report,
      );
      if (report.offline) {
        // Due items stay due while offline, so a retry timer would spin.
        // The network coming back or the next poll picks them up.
        _retry?.cancel();
      } else {
        await _armRetry(engine);
      }
      return report;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(syncing: false);
      rethrow;
    }
  }

  Future<void> _armRetry(SyncEngine engine) async {
    _retry?.cancel();
    final next = await engine.nextRetryAt();
    if (next == null || !ref.mounted) return;
    var wait = next.difference(ref.read(clockProvider)());
    if (wait.isNegative) wait = Duration.zero;
    _retry = Timer(wait + const Duration(milliseconds: 50), syncNow);
  }
}
