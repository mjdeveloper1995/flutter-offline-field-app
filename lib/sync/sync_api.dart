import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:field_sync/field_sync.dart';

/// What the app needs from a server.
abstract class SyncApi {
  Future<PushResult> push(PushRequest request);
  Future<PullResponse> pull(int cursor);
  Future<void> uploadFile(String id, Uint8List bytes);
}

/// Talks to the in-memory [SyncServer] through a JSON round trip, so demo
/// mode exercises the same wire format as the real server.
class InMemorySyncApi implements SyncApi {
  InMemorySyncApi(this.server);
  final SyncServer server;

  static Map<String, Object?> _wire(Map<String, Object?> json) =>
      jsonDecode(jsonEncode(json)) as Map<String, Object?>;

  @override
  Future<PushResult> push(PushRequest request) async {
    try {
      final result = server.push(PushRequest.fromJson(_wire(request.toJson())));
      return PushResult.fromJson(_wire(result.toJson()));
    } on PermanentSyncException {
      rethrow;
    }
  }

  @override
  Future<PullResponse> pull(int cursor) async =>
      PullResponse.fromJson(_wire(server.pull(cursor).toJson()));

  @override
  Future<void> uploadFile(String id, Uint8List bytes) async =>
      server.putPhoto(id, bytes.length);
}

/// Talks to the Dart server in `server/`.
class HttpSyncApi implements SyncApi {
  HttpSyncApi(String baseUrl, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );

  final Dio _dio;

  Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        throw NoConnectionException('Network error (${e.type.name})');
      }
      final code = e.response?.statusCode;
      if (code != null &&
          code >= 400 &&
          code < 500 &&
          code != 408 &&
          code != 429) {
        throw PermanentSyncException('HTTP $code: ${e.response?.data}');
      }
      throw TransientSyncException(
        code == null ? 'Network error (${e.type.name})' : 'HTTP $code',
      );
    }
  }

  @override
  Future<PushResult> push(PushRequest request) => _call(() async {
    final res = await _dio.post<Map<String, Object?>>(
      '/push',
      data: request.toJson(),
      options: Options(
        headers: {'Idempotency-Key': request.idempotencyKey},
        // 409 is a normal answer here: it carries the server copy.
        validateStatus: (s) => s == 200 || s == 409,
      ),
    );
    return PushResult.fromJson(res.data!);
  });

  @override
  Future<PullResponse> pull(int cursor) => _call(() async {
    final res = await _dio.get<Map<String, Object?>>(
      '/pull',
      queryParameters: {'cursor': cursor},
    );
    return PullResponse.fromJson(res.data!);
  });

  @override
  Future<void> uploadFile(String id, Uint8List bytes) => _call(() async {
    await _dio.put<void>(
      '/files/$id',
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          Headers.contentLengthHeader: bytes.length,
          Headers.contentTypeHeader: 'application/octet-stream',
        },
      ),
    );
  });
}
