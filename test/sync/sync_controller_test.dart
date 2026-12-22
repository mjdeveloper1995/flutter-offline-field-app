import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/providers.dart';
import 'package:field_log/sync/network_simulator.dart';
import 'package:field_log/sync/sync_api.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingApi extends InMemorySyncApi {
  _CountingApi(super.server);
  bool offline = false;
  int pushes = 0;

  @override
  Future<PushResult> push(PushRequest request) async {
    pushes++;
    if (offline) throw const NoConnectionException();
    return super.push(request);
  }
}

void main() {
  test('offline does not spin, and reconnecting sends what is due', () async {
    final server = SyncServer()..seed(demoJobs(DateTime(2026, 12, 14)));
    final api = _CountingApi(server);
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(MemoryFileStore()),
        syncApiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(db.close);
    addTearDown(container.dispose);

    container.listen(syncControllerProvider, (_, _) {});
    await container.read(syncControllerProvider.notifier).syncNow();

    final network = container.read(networkModeProvider.notifier);
    network.set(NetworkMode.offline);
    api.offline = true;
    await container.read(jobRepositoryProvider).update('JOB-1042', {
      'status': 'done',
    });
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(api.pushes, 1, reason: 'one debounced pass, no retry loop');

    api.offline = false;
    network.set(NetworkMode.online);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(server['JOB-1042']!.fields['status'], 'done');
  });
}
