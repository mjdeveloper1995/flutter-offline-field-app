import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/providers.dart';
import 'package:field_log/sync/network_mode.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('changing the network mode syncs what is waiting', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final server = InMemorySyncServer();
    seedDemoJobs(server, DateTime(2026, 12, 14));
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncStoreProvider.overrideWithValue(InMemorySyncStore()),
        fileStoreProvider.overrideWithValue(MemoryFileStore()),
        demoServerProvider.overrideWithValue(server),
      ],
    );
    addTearDown(db.close);
    addTearDown(container.dispose);

    final statuses = <SyncStatus>[];
    container.listen(syncControllerProvider, (_, s) => statuses.add(s));
    await container.read(syncControllerProvider.notifier).syncNow();
    expect(statuses.last.lastReport!.pulled, 7);

    final network = container.read(networkModeProvider.notifier)
      ..set(NetworkMode.offline);
    await container.read(jobRepositoryProvider).update('JOB-1042', {
      'status': 'done',
    });
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(server.read(jobsCollection, 'JOB-1042')!['status'], 'in_progress');

    network.set(NetworkMode.online);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(server.read(jobsCollection, 'JOB-1042')!['status'], 'done');
  });
}
