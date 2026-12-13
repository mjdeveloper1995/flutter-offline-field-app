import 'dart:convert';
import 'dart:io';

import 'package:field_sync/field_sync.dart';

import 'package:drift_flutter/drift_flutter.dart';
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
  final db = AppDatabase(driftDatabase(name: 'field_log'));

  // Demo mode: the "server" lives in the app too. Keep it on disk so it
  // stays in step with the local database across restarts.
  final demoFile = File(p.join(docs.path, 'demo_server.json'));
  final demoServer = SyncServer();
  if (demoFile.existsSync()) {
    demoServer.restore(
      jsonDecode(demoFile.readAsStringSync()) as Map<String, Object?>,
    );
  } else {
    demoServer.seed(demoJobs(DateTime.now()));
  }
  demoServer.onChange = () =>
      demoFile.writeAsStringSync(jsonEncode(demoServer.toJson()));

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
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
