import 'dart:convert';
import 'dart:io';

import 'package:field_log_server/server.dart';
import 'package:field_sync/field_sync.dart';
import 'package:shelf/shelf_io.dart' as io;

/// dart run bin/server.dart [--port 8080] [--data data.json]
Future<void> main(List<String> args) async {
  String? arg(String name) {
    final i = args.indexOf('--$name');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final port = int.parse(arg('port') ?? Platform.environment['PORT'] ?? '8080');
  final dataFile = File(arg('data') ?? 'data.json');

  final sync = SyncServer();
  if (dataFile.existsSync()) {
    sync.restore(
      jsonDecode(dataFile.readAsStringSync()) as Map<String, Object?>,
    );
    stdout.writeln('Loaded ${sync.records.length} jobs from ${dataFile.path}');
  } else {
    sync.seed(demoJobs(DateTime.now()));
    stdout.writeln('Seeded ${sync.records.length} demo jobs');
  }
  sync.onChange = () => dataFile.writeAsStringSync(jsonEncode(sync.toJson()));
  sync.onChange!();

  final server = await io.serve(
    buildHandler(sync),
    InternetAddress.anyIPv4,
    port,
  );
  stdout.writeln(
    'FieldLog sync server on http://${server.address.host}:${server.port}',
  );
}
