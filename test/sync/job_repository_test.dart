import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:field_log/data/database.dart';
import 'package:field_log/data/file_store.dart';
import 'package:field_log/data/job_repository.dart';
import 'package:field_log/sync/sync_logger.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:flutter_test/flutter_test.dart';

/// What FieldLog adds on top of field_sync.
void main() {
  final server = InMemorySyncServer();
  late SimulatedNetwork network;
  late AppDatabase db;
  late FieldSync sync;
  late SyncLogger logger;
  late JobRepository repo;

  setUp(() async {
    server
      ..restore(InMemorySyncServer().toJson())
      ..edit('jobs', 'J1', {'title': 'Solar', 'status': 'todo'});
    network = SimulatedNetwork(server.transport);
    db = AppDatabase(NativeDatabase.memory());
    final files = MemoryFileStore();
    sync = FieldSync(
      store: InMemorySyncStore(),
      transport: network,
      readFile: files.read,
    );
    logger = SyncLogger(sync, db);
    repo = JobRepository(sync, db, files);
    await sync.syncNow();
  });

  tearDown(() async {
    logger.dispose();
    await sync.dispose();
    await db.close();
  });

  test('a null value removes the field', () async {
    await repo.update('J1', {'status': 'done', 'title': null});
    await sync.syncNow();
    expect(server.read('jobs', 'J1'), {'status': 'done'});
  });

  test('photos added at the same time all end up in the list', () async {
    final ids = await Future.wait([
      for (var i = 0; i < 5; i++)
        repo.addFile('J1', Uint8List(10), field: 'a.photo'),
    ]);
    await sync.syncNow();
    expect(server.read('jobs', 'J1')!['a.photo'], unorderedEquals(ids));
    await pumpEventQueue();
    final files = await db.watchFiles().first;
    expect(files.where((f) => f.uploaded), hasLength(5));
  });

  test('a new signature replaces the old one', () async {
    await repo.addFile('J1', Uint8List(1), field: 'signature', append: false);
    final second = await repo.addFile(
      'J1',
      Uint8List(1),
      field: 'signature',
      append: false,
    );
    expect((await repo.getJob('J1'))!.signature, second);
  });

  test('a conflict is resolved field by field', () async {
    await repo.update('J1', {'status': 'done', 'title': 'Mine'});
    server.edit('jobs', 'J1', {'status': 'on_hold', 'title': 'Theirs'});
    await sync.syncNow();
    final conflict = (await repo.getJob('J1'))!.conflict!;
    await repo.resolveConflict(conflict, {'title'});
    await sync.syncNow();
    expect(server.read('jobs', 'J1'), {'status': 'done', 'title': 'Theirs'});
  });

  test('the log has one line for a long offline stretch', () async {
    await pumpEventQueue();
    network.condition = NetworkCondition.offline;
    await repo.update('J1', {'status': 'done'});
    for (var i = 0; i < 5; i++) {
      await sync.syncNow();
    }
    network.condition = NetworkCondition.online;
    await sync.syncNow();
    await pumpEventQueue();
    final log = await db.watchLog().first;
    expect(log.map((l) => l.message.split(' ').first), [
      'Sync',
      'Offline.',
      'Sync',
    ]);
  });
}
