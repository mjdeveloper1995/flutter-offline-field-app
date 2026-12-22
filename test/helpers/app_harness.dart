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
import 'package:field_log/sync/network_mode.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:field_sync_drift/field_sync_drift.dart';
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
    seedDemoJobs(server, this.now);
    db = AppDatabase(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncStoreProvider.overrideWithValue(store),
        fileStoreProvider.overrideWithValue(files),
        demoServerProvider.overrideWithValue(server),
        clockProvider.overrideWithValue(() => this.now),
        autoSyncProvider.overrideWithValue(false),
        photoSourceProvider.overrideWithValue(photos),
        networkProvider.overrideWith((ref) {
          final network = SimulatedNetwork(server.transport);
          ref.listen(
            networkModeProvider,
            (_, mode) => network.condition = mode.condition,
          );
          return network;
        }),
      ],
    );
  }

  DateTime now;
  final server = InMemorySyncServer();
  final store = DriftSyncStore(NativeDatabase.memory());
  late final AppDatabase db;
  late final ProviderContainer container;
  final files = MemoryFileStore();
  final photos = FakePhotoSource();

  set mode(NetworkMode m) =>
      container.read(networkModeProvider.notifier).set(m);

  Future<SyncReport> sync() => container.read(fieldSyncProvider).syncNow();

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
    await tester.runAsync(() async {
      container.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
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
