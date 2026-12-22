import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/data/job_repository.dart';
import 'package:field_log/sync/http_transport.dart';
import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_log_server/server.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf_io.dart' as io;

/// The app's data layer against the real HTTP server, over a socket.
void main() {
  late HttpServer http;
  late InMemorySyncServer server;
  late AppDatabase db;
  late JobRepository repo;
  late FieldSync sync;

  setUp(() async {
    server = InMemorySyncServer(pageSize: 3);
    seedDemoJobs(server, DateTime(2026, 12, 14));
    http = await io.serve(
      buildHandler(server),
      InternetAddress.loopbackIPv4,
      0,
    );
    db = AppDatabase(NativeDatabase.memory());
    final files = MemoryFileStore();
    sync = FieldSync(
      store: InMemorySyncStore(),
      transport: HttpSyncTransport('http://127.0.0.1:${http.port}'),
      readFile: files.read,
    );
    repo = JobRepository(sync, db, files);
  });

  tearDown(() async {
    await sync.dispose();
    await http.close(force: true);
    await db.close();
  });

  Fields remote(String id) => server.read(jobsCollection, id)!;

  test('pull, edit, upload and push over HTTP', () async {
    expect((await sync.syncNow()).pulled, 7);

    final photo = await repo.addFile(
      'JOB-1043',
      Uint8List(500),
      field: 'a.tag_photo',
    );
    await repo.update('JOB-1043', {'status': 'done', 'a.units': 12});
    final report = await sync.syncNow();

    expect((report.uploaded, report.pushed), (1, 1));
    expect(server.files[photo], hasLength(500));
    expect(remote('JOB-1043')['a.units'], 12);
    expect(remote('JOB-1043')['a.tag_photo'], [photo]);
    expect((await repo.getJob('JOB-1043'))!.syncState, SyncState.synced);
  });

  test('a 409 from the server turns into a merge, not an error', () async {
    await sync.syncNow();
    await repo.update('JOB-1044', {'status': 'in_progress'});
    server.edit(jobsCollection, 'JOB-1044', {'notes': 'Lift key with guard'});

    expect((await sync.syncNow()).merged, 1);
    expect(remote('JOB-1044')['status'], 'in_progress');
    expect(remote('JOB-1044')['notes'], 'Lift key with guard');
  });

  test('an unreachable server does not use up attempts', () async {
    await sync.syncNow();
    await http.close(force: true);
    await repo.update('JOB-1045', {'status': 'done'});
    expect((await sync.syncNow()).unavailable, isNotNull);
    expect((await sync.watchQueue().first).single.attempts, 0);
  });

  test('a refused change is marked as failed', () async {
    final port = http.port;
    await http.close(force: true);
    http = await io.serve(
      buildHandler(InMemorySyncServer(validate: (_) => 'Job is locked')),
      InternetAddress.loopbackIPv4,
      port,
    );
    await sync.collection(jobsCollection).create({'title': 'New'}, id: 'N');
    await sync.syncNow();
    final job = (await repo.getJob('N'))!;
    expect(job.syncState, SyncState.failed);
    expect(job.record.lastError, contains('Job is locked'));
  });
}
