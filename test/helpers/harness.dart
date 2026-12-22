import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/data/job_repository.dart';
import 'package:field_log/sync/network_simulator.dart';
import 'package:field_log/sync/sync_api.dart';
import 'package:field_log/sync/sync_engine.dart';
import 'package:field_sync/field_sync.dart';

/// A test clock you can move forward by hand.
class TestClock {
  TestClock([DateTime? start]) : now = start ?? DateTime(2026, 12, 14, 9);
  DateTime now;
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

/// Everything wired together the same way the app does it, but in memory.
class Harness {
  Harness({int seed = 1}) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    server = SyncServer(clock: clock.call);
    server.seed([
      {
        'id': 'J1',
        'title': 'Solar inspection',
        'status': 'todo',
        'checklist': [],
      },
      {'id': 'J2', 'title': 'Fire audit', 'status': 'todo', 'checklist': []},
    ]);
    db = AppDatabase(NativeDatabase.memory());
    files = MemoryFileStore();
    repo = JobRepository(db, files, clock: clock.call);
    api = SimulatedNetworkApi(
      _ServerErrors(InMemorySyncApi(server), () => serverErrors),
      mode: () => mode,
      random: Random(seed),
      latency: false,
    );
    engine = SyncEngine(
      db: db,
      api: api,
      files: files,
      clock: clock.call,
      backoff: Backoff(random: Random(seed), maxAttempts: 4),
    );
  }

  final clock = TestClock();
  late final SyncServer server;
  late final AppDatabase db;
  late final MemoryFileStore files;
  late final JobRepository repo;
  late final SimulatedNetworkApi api;
  late final SyncEngine engine;
  NetworkMode mode = NetworkMode.online;

  /// Makes every push fail with a 503.
  bool serverErrors = false;

  Future<SyncReport> sync() => engine.run();

  Future<void> syncUntilIdle({int maxRuns = 30}) async {
    for (var i = 0; i < maxRuns; i++) {
      await engine.run();
      final next = await engine.nextRetryAt();
      if (next == null) return;
      if (next.isAfter(clock.now)) clock.now = next;
    }
  }

  Future<Fields> local(String id) async => (await repo.getJob(id))!.fields;

  Uint8List bytes(int n) => Uint8List.fromList(List.filled(n, 7));

  Future<void> close() => db.close();
}

class _ServerErrors implements SyncApi {
  _ServerErrors(this.inner, this.failing);
  final SyncApi inner;
  final bool Function() failing;

  @override
  Future<PushResult> push(PushRequest request) => failing()
      ? throw const TransientSyncException('HTTP 503')
      : inner.push(request);

  @override
  Future<PullResponse> pull(int cursor) => inner.pull(cursor);

  @override
  Future<void> uploadFile(String id, Uint8List bytes) =>
      inner.uploadFile(id, bytes);
}
