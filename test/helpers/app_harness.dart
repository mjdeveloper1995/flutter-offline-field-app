import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:field_log/app.dart';
import 'package:field_log/core/router.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/providers.dart';
import 'package:field_log/services/photo_source.dart';
import 'package:field_log/sync/network_simulator.dart';
import 'package:field_log/sync/sync_api.dart';
import 'package:field_log/sync/sync_engine.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class FakePhotoSource implements PhotoSource {
  Uint8List? next;
  @override
  Future<Uint8List?> take() async => next;
}

/// The real app with in-memory storage, a fixed clock and no timers.
class AppHarness {
  AppHarness({DateTime? now}) : now = now ?? DateTime(2026, 12, 14, 8, 30) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    server = SyncServer(clock: () => this.now)..seed(demoJobs(this.now));
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        fileStoreProvider.overrideWithValue(files),
        demoServerProvider.overrideWithValue(server),
        clockProvider.overrideWithValue(() => this.now),
        autoSyncProvider.overrideWithValue(false),
        photoSourceProvider.overrideWithValue(photos),
        syncApiProvider.overrideWith(
          (ref) => SimulatedNetworkApi(
            InMemorySyncApi(server),
            mode: () => ref.read(networkModeProvider),
            latency: false,
          ),
        ),
      ],
    );
  }

  DateTime now;
  late final SyncServer server;
  late final AppDatabase db;
  late final ProviderContainer container;
  final files = MemoryFileStore();
  final photos = FakePhotoSource();

  set mode(NetworkMode m) =>
      container.read(networkModeProvider.notifier).set(m);

  Future<SyncReport> sync() => container.read(syncEngineProvider).run();

  /// Pumps the app at [location]. Real async work (database) runs inside
  /// runAsync, so call this from testWidgets.
  Future<void> pump(
    WidgetTester tester, {
    String location = '/',
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: FieldLogApp(
          router: buildRouter(initialLocation: location),
          themeMode: themeMode,
        ),
      ),
    );
    await settle(tester);
  }

  /// Lets database streams deliver, then settles the UI.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    // Let drift's stream-query cleanup timers run in fake time. The
    // in-memory database is simply dropped with the test.
    await tester.pump(const Duration(seconds: 1));
  }
}

/// A valid 1x1 PNG.
final tinyPng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkaPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);
