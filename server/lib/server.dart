import 'dart:convert';

import 'package:field_sync/field_sync.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

/// HTTP API around [SyncServer].
///
///   GET  /health
///   GET  /pull?cursor=N            -> PullResponse
///   POST /push                     -> PushResult (200 accepted, 409 conflict)
///   PUT  /files/:id                -> 204
///   POST /admin/edit/:id           -> SyncRecord (play "the office")
Handler buildHandler(SyncServer sync) {
  final router = Router()
    ..get('/health', (Request _) => _json({'ok': true, 'cursor': sync.cursor}))
    ..get('/pull', (Request req) {
      final cursor = int.tryParse(req.url.queryParameters['cursor'] ?? '0');
      if (cursor == null || cursor < 0) return _error(400, 'Bad cursor');
      return _json(sync.pull(cursor).toJson());
    })
    ..post('/push', (Request req) async {
      final PushRequest push;
      try {
        push = PushRequest.fromJson(await _body(req));
      } on Object {
        return _error(400, 'Bad push request');
      }
      try {
        final result = sync.push(push);
        return _json(
          result.toJson(),
          status: result is PushConflict ? 409 : 200,
        );
      } on PermanentSyncException catch (e) {
        return _error(404, e.message);
      }
    })
    ..put('/files/<id>', (Request req, String id) async {
      if (!RegExp(r'^[\w.-]{1,80}$').hasMatch(id)) return _error(400, 'Bad id');
      var size = 0;
      await for (final chunk in req.read()) {
        size += chunk.length;
        if (size > 10 * 1024 * 1024) return _error(413, 'File too large');
      }
      sync.putPhoto(id, size);
      return Response(204);
    })
    ..post('/admin/edit/<id>', (Request req, String id) async {
      try {
        final record = sync.edit(id, await _body(req));
        return _json(record.toJson());
      } on PermanentSyncException catch (e) {
        return _error(404, e.message);
      } on Object {
        return _error(400, 'Bad edit');
      }
    });

  return const Pipeline().addMiddleware(logRequests()).addHandler(router.call);
}

Future<Map<String, Object?>> _body(Request req) async =>
    jsonDecode(await req.readAsString()) as Map<String, Object?>;

Response _json(Object body, {int status = 200}) => Response(
  status,
  body: jsonEncode(body),
  headers: {'content-type': 'application/json'},
);

Response _error(int status, String message) =>
    _json({'error': message}, status: status);
