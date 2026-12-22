import 'dart:convert';
import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/testing.dart';
import 'package:field_sync_drift/field_sync_drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/file_store.dart';
import 'providers.dart';
import 'services/location_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final db = AppDatabase(driftDatabase(name: 'field_log_app'));
  final syncStore = DriftSyncStore(driftDatabase(name: 'field_log_sync'));

  // Demo mode: the "server" lives in the app too. Keep it on disk so it
  // stays in step with the local database across restarts.
  final demoFile = File(p.join(docs.path, 'demo_server_v2.json'));
  final demoServer = InMemorySyncServer();
  if (demoFile.existsSync()) {
    demoServer.restore(
      jsonDecode(demoFile.readAsStringSync()) as Map<String, Object?>,
    );
  } else {
    seedDemoJobs(demoServer, DateTime.now());
  }
  demoServer.onChange = () => demoFile.writeAsStringSync(
    jsonEncode(demoServer.toJson(includeFiles: false)),
  );

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        syncStoreProvider.overrideWithValue(syncStore),
        demoServerProvider.overrideWithValue(demoServer),
        fileStoreProvider.overrideWithValue(
          DiskFileStore(Directory(p.join(docs.path, 'files'))),
        ),
        locationServiceProvider.overrideWithValue(DeviceLocationService()),
      ],
      child: const FieldLogApp(),
    ),
  );
}
