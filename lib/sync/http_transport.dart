import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:field_sync/field_sync.dart';

/// Talks to the Dart server in `server/`.
class HttpSyncTransport implements SyncTransport {
  HttpSyncTransport(String baseUrl, {Dio? dio})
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
      // Never reached the server.
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        throw SyncUnavailableException('Network error (${e.type.name})');
      }
      final code = e.response?.statusCode;
      if (code != null &&
          code >= 400 &&
          code < 500 &&
          code != 408 &&
          code != 429) {
        throw SyncRejectedException('HTTP $code: ${e.response?.data}');
      }
      throw HttpSyncException(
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
        // 409 is a normal answer here: it carries the server copy.
        validateStatus: (s) => s == 200 || s == 409,
      ),
    );
    return PushResult.fromJson(res.data!);
  });

  @override
  Future<PullPage> pull(String? cursor) => _call(() async {
    final res = await _dio.get<Map<String, Object?>>(
      '/pull',
      queryParameters: {'cursor': ?cursor},
    );
    return PullPage.fromJson(res.data!);
  });

  @override
  Future<void> uploadFile(String fileId, Uint8List bytes) => _call(() async {
    await _dio.put<void>(
      '/files/$fileId',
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

/// A failure that is worth retrying: a timeout or a server error.
class HttpSyncException implements Exception {
  const HttpSyncException(this.message);
  final String message;
  @override
  String toString() => message;
}
