import 'dart:convert';

import 'package:field_log_server/server.dart';
import 'package:field_sync/field_sync.dart';
import 'package:field_sync/testing.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late InMemorySyncServer sync;
  late Handler handler;

  setUp(() {
    sync = InMemorySyncServer()..edit('jobs', 'J1', {'status': 'todo'});
    handler = buildHandler(sync);
  });

  Future<(int, Map<String, Object?>)> call(
    String method,
    String path, [
    Object? body,
  ]) async {
    final res = await handler(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
      ),
    );
    final text = await res.readAsString();
    return (
      res.statusCode,
      text.isEmpty
          ? <String, Object?>{}
          : jsonDecode(text) as Map<String, Object?>,
    );
  }

  test('health', () async {
    final (status, body) = await call('GET', '/health');
    expect(status, 200);
    expect(body['ok'], true);
  });

  test('pull returns all records from the start', () async {
    final (status, body) = await call('GET', '/pull');
    expect(status, 200);
    expect(PullPage.fromJson(body).records.single.ref.id, 'J1');
  });

  test('push accepted returns 200 with the new record', () async {
    final (status, body) = await call(
      'POST',
      '/push',
      const PushRequest(
        ref: RecordRef('jobs', 'J1'),
        baseVersion: 1,
        patch: FieldPatch(set: {'status': 'done'}),
        idempotencyKey: 'a',
      ).toJson(),
    );
    expect(status, 200);
    expect(PushResult.fromJson(body).record.version, 2);
  });

  test('push on a stale version returns 409 with the server copy', () async {
    sync.edit('jobs', 'J1', {'notes': 'x'});
    final (status, body) = await call(
      'POST',
      '/push',
      const PushRequest(
        ref: RecordRef('jobs', 'J1'),
        baseVersion: 1,
        patch: FieldPatch(set: {'status': 'done'}),
        idempotencyKey: 'b',
      ).toJson(),
    );
    expect(status, 409);
    expect(PushResult.fromJson(body), isA<PushConflict>());
  });

  test('bad requests return 400', () async {
    expect((await call('POST', '/push', {'nope': 1})).$1, 400);
    expect((await call('GET', '/pull?cursor=-1')).$1, 400);
  });

  test('file upload is stored', () async {
    final res = await handler(
      Request(
        'PUT',
        Uri.parse('http://localhost/files/p1.jpg'),
        body: List.filled(500, 1),
      ),
    );
    expect(res.statusCode, 204);
    expect(sync.files['p1.jpg'], hasLength(500));
  });

  test('admin edit of an unknown job returns 404', () async {
    expect((await call('POST', '/admin/edit/J9', {'a': 1})).$1, 404);
  });

  test('admin edit bumps the version', () async {
    final (status, body) = await call('POST', '/admin/edit/J1', {
      'notes': 'from office',
    });
    expect(status, 200);
    expect(SyncRecord.fromJson(body).version, 2);
  });
}
