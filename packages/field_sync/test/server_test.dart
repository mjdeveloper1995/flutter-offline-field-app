import 'package:field_sync/field_sync.dart';
import 'package:test/test.dart';

void main() {
  late SyncServer server;

  setUp(() {
    server = SyncServer(clock: () => DateTime.utc(2026, 12, 14));
    server.seed([
      {'id': 'J1', 'status': 'todo'},
      {'id': 'J2', 'status': 'todo'},
    ]);
  });

  PushRequest req(String id, int base, Fields changes, [String key = 'k1']) =>
      PushRequest(
        id: id,
        baseVersion: base,
        changes: changes,
        idempotencyKey: key,
      );

  test('seeded records start at version 1', () {
    expect(server['J1']!.version, 1);
  });

  test('push on the latest version is accepted and bumps the version', () {
    final result = server.push(req('J1', 1, {'status': 'done'}));
    expect(result, isA<PushAccepted>());
    expect(result.record.version, 2);
    expect(server['J1']!.fields['status'], 'done');
  });

  test('push on an old version is a conflict and changes nothing', () {
    server.edit('J1', {'notes': 'from office'});
    final result = server.push(req('J1', 1, {'status': 'done'}));
    expect(result, isA<PushConflict>());
    expect(result.record.version, 2);
    expect(server['J1']!.fields['status'], 'todo');
  });

  test('retry with the same idempotency key does not apply twice', () {
    final first = server.push(req('J1', 1, {'status': 'done'}, 'same'));
    final retry = server.push(req('J1', 1, {'status': 'done'}, 'same'));
    expect(retry, isA<PushAccepted>());
    expect(retry.record.version, first.record.version);
    expect(server['J1']!.version, 2);
  });

  test('a new record can be created from version 0', () {
    final result = server.push(req('J9', 0, {'status': 'todo'}));
    expect(result.record.version, 1);
    expect(server['J9']!.fields, {'id': 'J9', 'status': 'todo'});
  });

  test('pushing to an unknown record with a version fails for good', () {
    expect(
      () => server.push(req('nope', 3, {})),
      throwsA(isA<PermanentSyncException>()),
    );
  });

  test('pull(0) returns everything', () {
    final res = server.pull(0);
    expect(res.records.map((r) => r.id), containsAll(['J1', 'J2']));
    expect(res.cursor, server.cursor);
  });

  test('pull(cursor) returns only newer changes', () {
    final cursor = server.pull(0).cursor;
    server.edit('J2', {'status': 'done'});
    final res = server.pull(cursor);
    expect(res.records.single.id, 'J2');
    expect(server.pull(res.cursor).records, isEmpty);
  });

  test('wire format round-trips', () {
    final push = req('J1', 1, {
      'a.x': [1, 2],
    });
    expect(PushRequest.fromJson(push.toJson()).changes, {
      'a.x': [1, 2],
    });

    final accepted = server.push(push);
    final back = PushResult.fromJson(accepted.toJson());
    expect(back, isA<PushAccepted>());
    expect(back.record, accepted.record);

    final pull = server.pull(0);
    expect(PullResponse.fromJson(pull.toJson()).records.length, 2);
  });

  test('demo data seeds jobs with checklists', () {
    final jobs = demoJobs(DateTime(2026, 12, 14, 8));
    expect(jobs, hasLength(7));
    for (final job in jobs) {
      expect(job['checklist'], isA<List>());
      expect(job['title'], isNotEmpty);
    }
  });

  test('snapshot restores records, cursor and photos', () {
    server.edit('J1', {'status': 'done'});
    server.putPhoto('p1', 99);
    final copy = SyncServer()..restore(server.toJson());
    expect(copy['J1'], server['J1']);
    expect(copy.cursor, server.cursor);
    expect(copy.photos, {'p1': 99});
    expect(copy.pull(server.cursor).records, isEmpty);
  });

  test('onChange fires on every write', () {
    var calls = 0;
    server.onChange = () => calls++;
    server.edit('J1', {'a': 1});
    server.push(req('J2', 1, {'b': 2}));
    server.putPhoto('x', 1);
    expect(calls, 3);
  });
}
