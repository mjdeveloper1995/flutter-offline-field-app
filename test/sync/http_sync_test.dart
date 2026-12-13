import 'dart:io';

import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/data/job.dart';
import 'package:field_log/data/job_repository.dart';
import 'package:field_log/sync/sync_api.dart';
import 'package:field_log/sync/sync_engine.dart';
import 'package:field_log_server/server.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf_io.dart' as io;

/// The app's sync engine against the real HTTP server, over a socket.
void main() {
  late HttpServer http;
  late SyncServer server;
  late AppDatabase db;
  late JobRepository repo;
  late SyncEngine engine;

  setUp(() async {
    server = SyncServer()..seed(demoJobs(DateTime(2026, 12, 14)));
    http = await io.serve(
      buildHandler(server),
      InternetAddress.loopbackIPv4,
      0,
    );
    db = AppDatabase(NativeDatabase.memory());
    final files = MemoryFileStore();
    repo = JobRepository(db, files);
    engine = SyncEngine(
      db: db,
      api: HttpSyncApi('http://127.0.0.1:${http.port}'),
      files: files,
    );
  });

  tearDown(() async {
    await http.close(force: true);
    await db.close();
  });

  test('pull, edit, upload and push over HTTP', () async {
    final first = await engine.run();
    expect(first.pulled, 7);

    final photo = await repo.addFile(
      'JOB-1043',
      PngBytes.one,
      field: 'a.tag_photo',
    );
    await repo.update('JOB-1043', {'status': 'done', 'a.units': 12});
    final report = await engine.run();

    expect(report.uploaded, 1);
    expect(report.pushed, 1);
    expect(server.photos[photo], PngBytes.one.length);
    expect(server['JOB-1043']!.fields['a.units'], 12);
    expect((await repo.getJob('JOB-1043'))!.syncState, SyncState.synced);
  });

  test('a 409 from the server turns into a merge, not an error', () async {
    await engine.run();
    await repo.update('JOB-1044', {'status': 'in_progress'});
    server.edit('JOB-1044', {'notes': 'Office: lift key with guard'});

    await engine.run();
    await engine.run();

    final remote = server['JOB-1044']!.fields;
    expect(remote['status'], 'in_progress');
    expect(remote['notes'], 'Office: lift key with guard');
  });

  test('server down is a retryable failure', () async {
    await engine.run();
    await http.close(force: true);
    await repo.update('JOB-1045', {'status': 'done'});
    final report = await engine.run();
    expect(report.failed, 1);
    final entry = (await db.select(db.outbox).get()).single;
    expect(entry.state, 'pending');
    expect(entry.lastError, contains('Network error'));
  });
}

abstract final class PngBytes {
  static final one = File('test/helpers/harness.dart').readAsBytesSync();
}
