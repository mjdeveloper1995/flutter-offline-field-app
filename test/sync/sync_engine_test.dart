import 'package:field_log/data/job.dart';
import 'package:field_log/sync/network_simulator.dart';
import 'package:field_sync/field_sync.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/harness.dart';

void main() {
  late Harness h;

  setUp(() async {
    h = Harness();
    await h.sync(); // first pull
  });
  tearDown(() => h.close());

  test('first sync pulls every job from the server', () async {
    final jobs = await h.repo.watchJobs().first;
    expect(jobs.map((j) => j.id), unorderedEquals(['J1', 'J2']));
    expect(jobs.every((j) => j.syncState == SyncState.synced), isTrue);
  });

  test('a local edit is pushed and the job ends up synced', () async {
    await h.repo.update('J1', {'status': 'done'});
    expect((await h.repo.getJob('J1'))!.syncState, SyncState.pending);

    final report = await h.sync();
    expect(report.pushed, 1);
    expect(h.server['J1']!.fields['status'], 'done');
    final job = (await h.repo.getJob('J1'))!;
    expect(job.syncState, SyncState.synced);
    expect(job.version, 2);
  });

  test(
    'offline edits wait in the outbox and go out when back online',
    () async {
      h.mode = NetworkMode.offline;
      await h.repo.update('J1', {'notes': 'Gate locked, called security'});
      await h.repo.update('J1', {'status': 'in_progress'});
      await h.repo.update('J2', {'status': 'done'});

      final offline = await h.sync();
      expect(offline.offline, isTrue);
      expect(h.server['J1']!.version, 1);
      expect(await h.db.select(h.db.outbox).get(), hasLength(2));

      h.mode = NetworkMode.online;
      await h.syncUntilIdle();
      expect(h.server['J1']!.fields['notes'], 'Gate locked, called security');
      expect(h.server['J1']!.fields['status'], 'in_progress');
      expect(h.server['J2']!.fields['status'], 'done');
      expect(await h.db.select(h.db.outbox).get(), isEmpty);
    },
  );

  test('many edits to one job collapse into one push', () async {
    for (var i = 0; i < 10; i++) {
      await h.repo.update('J1', {'a.units': i});
    }
    final report = await h.sync();
    expect(report.pushed, 1);
    expect(h.server['J1']!.version, 2);
    expect(h.server['J1']!.fields['a.units'], 9);
  });

  test('pull brings in server changes for clean jobs', () async {
    h.server.edit('J2', {'notes': 'Customer moved it to 3 PM'});
    final report = await h.sync();
    expect(report.pulled, 1);
    expect((await h.local('J2'))['notes'], 'Customer moved it to 3 PM');
  });

  test('edits to different fields on both sides merge on their own', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'status': 'done'});
    h.server.edit('J1', {'notes': 'Office: bring ladder'});

    h.mode = NetworkMode.online;
    await h.syncUntilIdle();

    final server = h.server['J1']!.fields;
    expect(server['status'], 'done');
    expect(server['notes'], 'Office: bring ladder');
    final job = (await h.repo.getJob('J1'))!;
    expect(job.fields, server);
    expect(job.syncState, SyncState.synced);
  });

  test('the same field changed on both sides becomes a conflict', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'notes': 'Mine'});
    h.server.edit('J1', {'notes': 'Theirs'});

    h.mode = NetworkMode.online;
    final report = await h.sync();
    expect(report.conflicts, 1);
    final job = (await h.repo.getJob('J1'))!;
    expect(job.syncState, SyncState.conflict);
    expect(job.serverCopy!.fields['notes'], 'Theirs');
    expect(job.fields['notes'], 'Mine', reason: 'local edit is never lost');
    expect(h.server['J1']!.fields['notes'], 'Theirs');
  });

  test('a conflicting job is not pushed until resolved', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'notes': 'Mine'});
    h.server.edit('J1', {'notes': 'Theirs'});
    h.mode = NetworkMode.online;
    await h.sync();

    final again = await h.sync();
    expect(again.pushed, 0);
    expect(h.server['J1']!.fields['notes'], 'Theirs');
  });

  test('resolving with "mine" pushes the local value', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'notes': 'Mine', 'status': 'done'});
    h.server.edit('J1', {'notes': 'Theirs', 'priority': 'high'});
    h.mode = NetworkMode.online;
    await h.sync();

    await h.repo.resolveConflict('J1', {});
    await h.syncUntilIdle();

    final server = h.server['J1']!.fields;
    expect(server['notes'], 'Mine');
    expect(server['status'], 'done');
    expect(server['priority'], 'high');
    expect((await h.repo.getJob('J1'))!.syncState, SyncState.synced);
  });

  test('resolving with "server" keeps theirs and pushes the rest', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'notes': 'Mine', 'status': 'done'});
    h.server.edit('J1', {'notes': 'Theirs'});
    h.mode = NetworkMode.online;
    await h.sync();

    await h.repo.resolveConflict('J1', {'notes'});
    await h.syncUntilIdle();

    final server = h.server['J1']!.fields;
    expect(server['notes'], 'Theirs');
    expect(server['status'], 'done');
    expect((await h.local('J1')), server);
  });

  test('resolving to exactly the server copy leaves nothing to push', () async {
    h.mode = NetworkMode.offline;
    await h.repo.update('J1', {'notes': 'Mine'});
    h.server.edit('J1', {'notes': 'Theirs'});
    h.mode = NetworkMode.online;
    await h.sync();

    await h.repo.resolveConflict('J1', {'notes'});
    expect(await h.db.select(h.db.outbox).get(), isEmpty);
    expect((await h.repo.getJob('J1'))!.syncState, SyncState.synced);
  });

  test('failed pushes back off and give up after max attempts', () async {
    await h.repo.update('J1', {'status': 'done'});
    h.serverErrors = true;
    await h.sync();
    final entry = (await h.db.select(h.db.outbox).get()).single;
    expect(entry.attempts, 1);
    expect(entry.nextAttemptAt.isAfter(h.clock.now), isTrue);

    // Not due yet: nothing is attempted.
    await h.sync();
    expect((await h.db.select(h.db.outbox).get()).single.attempts, 1);
  });

  test('being offline never uses up attempts', () async {
    final photo = await h.repo.addFile('J2', h.bytes(10), field: 'a.photo');
    await h.repo.update('J1', {'status': 'done'});
    h.mode = NetworkMode.offline;
    for (var i = 0; i < 20; i++) {
      await h.sync();
      h.clock.advance(const Duration(minutes: 10));
    }
    final entries = await h.db.select(h.db.outbox).get();
    expect(entries.map((e) => (e.state, e.attempts)), [
      ('pending', 0),
      ('pending', 0),
    ]);

    final log = await h.repo.watchLog().first;
    expect(log.where((l) => l.message.startsWith('Offline')), hasLength(1));

    // Back online, everything goes out on its own.
    h.mode = NetworkMode.online;
    await h.sync();
    expect(h.server['J1']!.fields['status'], 'done');
    expect(h.server['J2']!.fields['a.photo'], [photo]);
  });

  test(
    'a job that keeps failing is parked as failed, then retried on demand',
    () async {
      await h.repo.update('J1', {'status': 'done'});
      h.serverErrors = true;
      for (var i = 0; i < 4; i++) {
        await h.sync();
        h.clock.advance(const Duration(minutes: 10));
      }
      expect((await h.repo.getJob('J1'))!.syncState, SyncState.failed);

      h.serverErrors = false;
      await h.sync();
      expect(
        h.server['J1']!.version,
        1,
        reason: 'parked items wait for a retry',
      );

      await h.repo.retryFailed();
      await h.sync();
      expect(h.server['J1']!.fields['status'], 'done');
    },
  );

  test(
    'flaky network with lost responses never applies a change twice',
    () async {
      h.mode = NetworkMode.flaky;
      for (var i = 0; i < 5; i++) {
        await h.repo.update('J1', {'a.units': i});
        await h.repo.update('J2', {'a.units': i * 10});
        await h.syncUntilIdle(maxRuns: 60);
      }
      h.mode = NetworkMode.online;
      await h.repo.retryFailed();
      await h.syncUntilIdle();

      expect(h.server['J1']!.fields['a.units'], 4);
      expect(h.server['J2']!.fields['a.units'], 40);
      expect(await h.local('J1'), h.server['J1']!.fields);
      expect(await h.local('J2'), h.server['J2']!.fields);
      // 5 real changes per job, plus version 1 = at most 6.
      expect(h.server['J1']!.version, lessThanOrEqualTo(6));
    },
  );

  test('edits made while a push is in flight are not lost', () async {
    await h.repo.update('J1', {'status': 'in_progress'});
    final run = h.sync();
    await h.repo.update('J1', {'notes': 'typed during sync'});
    await run;
    await h.syncUntilIdle();
    expect(h.server['J1']!.fields['status'], 'in_progress');
    expect(h.server['J1']!.fields['notes'], 'typed during sync');
  });

  test('photos upload before the job that points to them', () async {
    h.mode = NetworkMode.offline;
    final id = await h.repo.addFile('J1', h.bytes(2048), field: 'a.photo');
    expect((await h.local('J1'))['a.photo'], [id]);

    h.mode = NetworkMode.online;
    final report = await h.sync();
    expect(report.uploaded, 1);
    expect(report.pushed, 1);
    expect(h.server.photos[id], 2048);
    expect(h.server['J1']!.fields['a.photo'], [id]);
  });

  test('a job waits while its photo upload keeps failing', () async {
    final id = await h.repo.addFile('J1', h.bytes(10), field: 'a.photo');
    h.files.files.remove(id); // file vanished from disk
    final report = await h.sync();
    expect(report.pushed, 0);
    expect(h.server['J1']!.fields.containsKey('a.photo'), isFalse);
    final upload = (await h.db.select(h.db.uploads).get()).single;
    expect(upload.state, 'dead');
  });

  test('concurrent run() calls share one pass', () async {
    await h.repo.update('J1', {'status': 'done'});
    final a = h.sync();
    final b = h.sync();
    expect(identical(await a, await b), isTrue);
    expect(h.server['J1']!.version, 2);
  });

  test('sync activity is written to the log', () async {
    await h.repo.update('J1', {'status': 'done'});
    await h.sync();
    final log = await h.repo.watchLog().first;
    expect(log.first.message, contains('pushed 1'));
  });

  test('nextRetryAt reports the earliest due item', () async {
    expect(await h.engine.nextRetryAt(), isNull);
    h.serverErrors = true;
    await h.repo.update('J1', {'status': 'done'});
    await h.sync();
    final next = await h.engine.nextRetryAt();
    expect(next, isNotNull);
    expect(next!.isAfter(h.clock.now), isTrue);
  });

  test('server records unknown locally are inserted on pull', () async {
    h.server.push(
      const PushRequest(
        id: 'J9',
        baseVersion: 0,
        changes: {'title': 'New'},
        idempotencyKey: 'n',
      ),
    );
    await h.sync();
    expect((await h.local('J9'))['title'], 'New');
  });
}
