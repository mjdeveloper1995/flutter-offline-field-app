import 'dart:async';

import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/database.dart';
import 'data/file_store.dart';
import 'data/job.dart';
import 'data/job_repository.dart';
import 'services/location_service.dart';
import 'services/photo_source.dart';
import 'sync/http_transport.dart';
import 'sync/network_mode.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_logger.dart';

/// Set with `--dart-define=SYNC_URL=http://10.0.2.2:8080` to use the real
/// server. Empty means demo mode with an in-memory server.
const syncUrl = String.fromEnvironment('SYNC_URL');

// Overridden in main() and in tests.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError(),
);
final syncStoreProvider = Provider<SyncStore>(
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
final demoServerProvider = Provider<InMemorySyncServer>((ref) {
  final server = InMemorySyncServer();
  seedDemoJobs(server, ref.watch(clockProvider)());
  return server;
});

final networkProvider = Provider<SimulatedNetwork>((ref) {
  final network = SimulatedNetwork(
    ref.watch(isDemoProvider)
        ? ref.watch(demoServerProvider).transport
        : HttpSyncTransport(syncUrl),
  );
  ref.listen(networkModeProvider, fireImmediately: true, (_, mode) {
    network
      ..condition = mode.condition
      ..latency = mode.latency;
  });
  return network;
});

final fieldSyncProvider = Provider<FieldSync>((ref) {
  final files = ref.watch(fileStoreProvider);
  final clock = ref.watch(clockProvider);
  final sync = FieldSync(
    store: ref.watch(syncStoreProvider),
    transport: ref.watch(networkProvider),
    readFile: files.read,
    clock: clock,
  );
  final logger = SyncLogger(sync, ref.watch(databaseProvider), clock: clock);
  ref.onDispose(() {
    logger.dispose();
    unawaited(sync.dispose());
  });
  return sync;
});

final jobRepositoryProvider = Provider<JobRepository>(
  (ref) => JobRepository(
    ref.watch(fieldSyncProvider),
    ref.watch(databaseProvider),
    ref.watch(fileStoreProvider),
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

/// Everything that waits to be sent, changes and files.
final queueProvider = StreamProvider<List<QueueItem>>(
  (ref) => ref.watch(fieldSyncProvider).watchQueue(),
);

final filesProvider = StreamProvider<List<FileRow>>(
  (ref) => ref.watch(databaseProvider).watchFiles(),
);

final syncLogProvider = StreamProvider<List<SyncLogRow>>(
  (ref) => ref.watch(databaseProvider).watchLog(),
);
