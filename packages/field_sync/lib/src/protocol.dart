import 'record.dart';

/// "Here is what I changed, starting from version [baseVersion]."
class PushRequest {
  const PushRequest({
    required this.id,
    required this.baseVersion,
    required this.changes,
    required this.idempotencyKey,
  });

  factory PushRequest.fromJson(Map<String, Object?> json) => PushRequest(
    id: json['id']! as String,
    baseVersion: json['baseVersion']! as int,
    changes: Map<String, Object?>.from(json['changes']! as Map),
    idempotencyKey: json['idempotencyKey']! as String,
  );

  final String id;
  final int baseVersion;
  final Fields changes;

  /// Same key = same request. If a response gets lost and the client
  /// retries, the server replays the first answer instead of applying the
  /// change twice.
  final String idempotencyKey;

  Map<String, Object?> toJson() => {
    'id': id,
    'baseVersion': baseVersion,
    'changes': changes,
    'idempotencyKey': idempotencyKey,
  };
}

sealed class PushResult {
  const PushResult(this.record);

  factory PushResult.fromJson(Map<String, Object?> json) {
    final record = SyncRecord.fromJson(
      Map<String, Object?>.from(json['record']! as Map),
    );
    return switch (json['status']) {
      'accepted' => PushAccepted(record),
      'conflict' => PushConflict(record),
      final s => throw FormatException('Unknown push status $s'),
    };
  }

  /// The server's copy after the push.
  final SyncRecord record;

  Map<String, Object?> toJson() => {
    'status': switch (this) {
      PushAccepted() => 'accepted',
      PushConflict() => 'conflict',
    },
    'record': record.toJson(),
  };
}

/// Changes applied; [record] is the new server copy.
class PushAccepted extends PushResult {
  const PushAccepted(super.record);
}

/// Someone else changed the record first. Nothing was applied; [record]
/// is the current server copy to merge with.
class PushConflict extends PushResult {
  const PushConflict(super.record);
}

class PullResponse {
  const PullResponse({required this.records, required this.cursor});

  factory PullResponse.fromJson(Map<String, Object?> json) => PullResponse(
    records: [
      for (final r in json['records']! as List)
        SyncRecord.fromJson(Map<String, Object?>.from(r as Map)),
    ],
    cursor: json['cursor']! as int,
  );

  /// Records changed since the cursor the client sent.
  final List<SyncRecord> records;

  /// Send this next time to get only newer changes.
  final int cursor;

  Map<String, Object?> toJson() => {
    'records': [for (final r in records) r.toJson()],
    'cursor': cursor,
  };
}

/// The request never got a usable answer: no network, timeout, 5xx.
/// Safe to retry with the same idempotency key.
class TransientSyncException implements Exception {
  const TransientSyncException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The request never reached the server because there is no connection.
///
/// Unlike other transient failures this says nothing about the request
/// itself, so it must not count as a failed attempt.
class NoConnectionException extends TransientSyncException {
  const NoConnectionException([super.message = 'No network']);
}

/// The server refused the request for good (bad input, unknown record).
/// Retrying the same request won't help.
class PermanentSyncException implements Exception {
  const PermanentSyncException(this.message);
  final String message;
  @override
  String toString() => message;
}
