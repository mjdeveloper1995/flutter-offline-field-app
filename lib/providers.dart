import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/database.dart';
import 'data/file_store.dart';
import 'data/job.dart';
import 'data/job_repository.dart';
import 'services/location_service.dart';
import 'services/photo_source.dart';
import 'sync/network_simulator.dart';
import 'sync/sync_api.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_engine.dart';

/// Set with `--dart-define=SYNC_URL=http://10.0.2.2:8080` to use the real
/// server. Empty means demo mode with an in-memory server.
const syncUrl = String.fromEnvironment('SYNC_URL');

// Overridden in main() and in tests.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError(),
);
final fileStoreProvider = Provider<FileStore>(
  (ref) => throw UnimplementedError(),
);
final locationServiceProvider = Provider<LocationService>(
  (ref) => DemoLocationService(),
);
final photoSourceProvider = Provider<PhotoSource>((ref) => CameraPhotoSource());
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Turned off in widget tests so no timers run.
final autoSyncProvider = Provider<bool>((ref) => true);

/// Whether the network simulator applies (always in demo mode).
final isDemoProvider = Provider<bool>((ref) => syncUrl.isEmpty);

class NetworkModeNotifier extends Notifier<NetworkMode> {
  @override
  NetworkMode build() => NetworkMode.online;
  void set(NetworkMode mode) => state = mode;
}

final networkModeProvider = NotifierProvider<NetworkModeNotifier, NetworkMode>(
  NetworkModeNotifier.new,
);

/// The demo server, also used for "simulate a teammate edit".
final demoServerProvider = Provider<SyncServer>((ref) {
  final server = SyncServer(clock: ref.watch(clockProvider));
  server.seed(demoJobs(ref.watch(clockProvider)()));
  return server;
});

final syncApiProvider = Provider<SyncApi>((ref) {
  final SyncApi inner = ref.watch(isDemoProvider)
      ? InMemorySyncApi(ref.watch(demoServerProvider))
      : HttpSyncApi(syncUrl);
  return SimulatedNetworkApi(inner, mode: () => ref.read(networkModeProvider));
});

final jobRepositoryProvider = Provider<JobRepository>(
  (ref) => JobRepository(
    ref.watch(databaseProvider),
    ref.watch(fileStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => SyncEngine(
    db: ref.watch(databaseProvider),
    api: ref.watch(syncApiProvider),
    files: ref.watch(fileStoreProvider),
    clock: ref.watch(clockProvider),
  ),
);

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);

final jobsProvider = StreamProvider<List<Job>>(
  (ref) => ref.watch(jobRepositoryProvider).watchJobs(),
);

final jobProvider = StreamProvider.family<Job?, String>(
  (ref, id) => ref.watch(jobRepositoryProvider).watchJob(id),
);

final outboxProvider = StreamProvider<List<OutboxRow>>(
  (ref) => ref.watch(jobRepositoryProvider).watchOutbox(),
);

final uploadsProvider = StreamProvider<List<UploadRow>>(
  (ref) => ref.watch(jobRepositoryProvider).watchUploads(),
);

final syncLogProvider = StreamProvider<List<SyncLogRow>>(
  (ref) => ref.watch(jobRepositoryProvider).watchLog(),
);
