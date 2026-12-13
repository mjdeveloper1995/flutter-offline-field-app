import 'merge.dart';
import 'protocol.dart';
import 'record.dart';

/// The server side of the protocol, in memory.
///
/// Used by the Dart server in `server/`, by the app's demo mode and by
/// tests, so all three behave exactly the same.
class SyncServer {
  SyncServer({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final _records = <String, SyncRecord>{};

  /// Change sequence number per record, for delta pulls.
  final _seq = <String, int>{};
  int _cursor = 0;
  final _idempotency = <String, PushResult>{};
  final _photos = <String, int>{};

  /// Called after every change, e.g. to persist a snapshot.
  void Function()? onChange;

  int get cursor => _cursor;
  Iterable<SyncRecord> get records => _records.values;
  SyncRecord? operator [](String id) => _records[id];
  Map<String, int> get photos => Map.unmodifiable(_photos);

  /// Loads records as version 1 (no history).
  void seed(Iterable<Fields> items) {
    for (final fields in items) {
      final id = fields['id']! as String;
      _store(
        SyncRecord(id: id, version: 1, updatedAt: _clock(), fields: fields),
      );
    }
  }

  void _store(SyncRecord record) {
    _records[record.id] = record;
    _seq[record.id] = ++_cursor;
    onChange?.call();
  }

  /// Snapshot of the server state (records, change sequence, photos).
  Map<String, Object?> toJson() => {
    'cursor': _cursor,
    'records': [
      for (final r in _records.values) {...r.toJson(), 'seq': _seq[r.id]},
    ],
    'photos': _photos,
  };

  /// Restores a [toJson] snapshot.
  void restore(Map<String, Object?> json) {
    _records.clear();
    _seq.clear();
    for (final raw in json['records']! as List) {
      final map = Map<String, Object?>.from(raw as Map);
      final record = SyncRecord.fromJson(map);
      _records[record.id] = record;
      _seq[record.id] = map['seq']! as int;
    }
    _cursor = json['cursor']! as int;
    _photos
      ..clear()
      ..addAll(Map<String, int>.from(json['photos']! as Map));
  }

  PushResult push(PushRequest request) {
    final cached = _idempotency[request.idempotencyKey];
    if (cached != null) return cached;

    final current = _records[request.id];
    final PushResult result;
    if (current == null) {
      if (request.baseVersion != 0) {
        throw PermanentSyncException('Unknown record ${request.id}');
      }
      final record = SyncRecord(
        id: request.id,
        version: 1,
        updatedAt: _clock(),
        fields: applyChanges({'id': request.id}, request.changes),
      );
      _store(record);
      result = PushAccepted(record);
    } else if (current.version != request.baseVersion) {
      // Don't cache conflicts: the client merges and sends a new key.
      return PushConflict(current);
    } else {
      final record = current.copyWith(
        version: current.version + 1,
        updatedAt: _clock(),
        fields: applyChanges(current.fields, request.changes),
      );
      _store(record);
      result = PushAccepted(record);
    }
    _idempotency[request.idempotencyKey] = result;
    return result;
  }

  PullResponse pull(int since) => PullResponse(
    records: [
      for (final e in _records.entries)
        if (_seq[e.key]! > since) e.value,
    ],
    cursor: _cursor,
  );

  void putPhoto(String id, int bytes) {
    _photos[id] = bytes;
    onChange?.call();
  }

  /// Simulates a teammate (or the back office) editing a record directly.
  SyncRecord edit(String id, Fields changes) {
    final current = _records[id];
    if (current == null) throw PermanentSyncException('Unknown record $id');
    final record = current.copyWith(
      version: current.version + 1,
      updatedAt: _clock(),
      fields: applyChanges(current.fields, changes),
    );
    _store(record);
    return record;
  }
}
