import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:field_sync/field_sync.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';
import 'file_store.dart';
import 'job.dart';

/// Every local change goes through here: write the job, then make sure the
/// outbox knows it has to be pushed. Both in one transaction, so a crash
/// can never leave an edit that the sync engine doesn't know about.
class JobRepository {
  JobRepository(this.db, this.files, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final FileStore files;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  Stream<List<Job>> watchJobs() {
    final query = db.select(db.jobs).join([
      leftOuterJoin(db.outbox, db.outbox.jobId.equalsExp(db.jobs.id)),
    ]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          _toJob(row.readTable(db.jobs), row.readTableOrNull(db.outbox)),
      ]..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt)),
    );
  }

  Stream<Job?> watchJob(String id) =>
      watchJobs().map((jobs) => jobs.where((j) => j.id == id).firstOrNull);

  Future<Job?> getJob(String id) async {
    final row = await (db.select(
      db.jobs,
    )..where((j) => j.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final out = await (db.select(
      db.outbox,
    )..where((o) => o.jobId.equals(id))).getSingleOrNull();
    return _toJob(row, out);
  }

  Job _toJob(JobRow row, OutboxRow? out) => Job.fromRow(
    id: row.id,
    data: row.data,
    base: row.base,
    version: row.version,
    conflict: row.conflict,
    hasPending: out != null,
    hasFailed: out?.state == 'dead',
  );

  Stream<List<OutboxRow>> watchOutbox() => (db.select(
    db.outbox,
  )..orderBy([(o) => OrderingTerm(expression: o.createdAt)])).watch();

  Stream<List<UploadRow>> watchUploads() => db.select(db.uploads).watch();

  Stream<List<SyncLogRow>> watchLog({int limit = 50}) =>
      (db.select(db.syncLog)
            ..orderBy([(l) => OrderingTerm.desc(l.id)])
            ..limit(limit))
          .watch();

  /// Applies [changes] to a job and queues it for sync.
  Future<void> update(String jobId, Fields changes) => db.transaction(() async {
    final row = await (db.select(
      db.jobs,
    )..where((j) => j.id.equals(jobId))).getSingle();
    final data = applyChanges(_decode(row.data), changes);
    await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
      JobsCompanion(data: Value(jsonEncode(data)), updatedAt: Value(_clock())),
    );
    await _enqueue(jobId);
  });

  /// Saves a photo or signature, queues the upload, and attaches it to
  /// the job, all offline.
  Future<String> addFile(
    String jobId,
    Uint8List bytes, {
    required String field,
    bool append = true,
    String ext = 'jpg',
  }) async {
    final id = await files.save(bytes, ext: ext);
    await db.transaction(() async {
      await db
          .into(db.uploads)
          .insert(
            UploadsCompanion.insert(
              id: id,
              jobId: jobId,
              bytes: bytes.length,
              nextAttemptAt: _clock(),
            ),
          );
      final row = await (db.select(
        db.jobs,
      )..where((j) => j.id.equals(jobId))).getSingle();
      final data = _decode(row.data);
      final value = append
          ? [...(data[field] as List? ?? const []).cast<String>(), id]
          : id;
      await update(jobId, {field: value});
    });
    return id;
  }

  /// Resolves a conflict. [useServer] lists the conflicting fields where
  /// the user picked the server value; the rest keep the local value.
  Future<void> resolveConflict(String jobId, Set<String> useServer) =>
      db.transaction(() async {
        final row = await (db.select(
          db.jobs,
        )..where((j) => j.id.equals(jobId))).getSingle();
        final conflict = row.conflict;
        if (conflict == null) return;
        final server = SyncRecord.fromJson(_decode(conflict));
        final result = threeWayMerge(
          base: _decode(row.base),
          local: _decode(row.data),
          remote: server.fields,
        );
        final resolved = Map<String, Object?>.of(result.merged);
        for (final c in result.conflicts) {
          if (useServer.contains(c.field)) {
            if (c.remote == null) {
              resolved.remove(c.field);
            } else {
              resolved[c.field] = c.remote;
            }
          }
        }
        await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
          JobsCompanion(
            data: Value(jsonEncode(resolved)),
            base: Value(jsonEncode(server.fields)),
            version: Value(server.version),
            conflict: const Value(null),
            updatedAt: Value(_clock()),
          ),
        );
        if (diffFields(server.fields, resolved).isEmpty) {
          await (db.delete(
            db.outbox,
          )..where((o) => o.jobId.equals(jobId))).go();
        } else {
          await _enqueue(jobId, freshKey: true);
        }
        await db.log('ok', 'Conflict on $jobId resolved', _clock());
      });

  /// Puts failed items back in the queue right away.
  Future<void> retryFailed() => db.transaction(() async {
    final reset = OutboxCompanion(
      state: const Value('pending'),
      attempts: const Value(0),
      nextAttemptAt: Value(_clock()),
    );
    await (db.update(
      db.outbox,
    )..where((o) => o.state.equals('dead'))).write(reset);
    await (db.update(db.uploads)..where((u) => u.state.equals('dead'))).write(
      UploadsCompanion(
        state: const Value('pending'),
        attempts: const Value(0),
        nextAttemptAt: Value(_clock()),
      ),
    );
  });

  Future<void> _enqueue(String jobId, {bool freshKey = false}) async {
    final existing = await (db.select(
      db.outbox,
    )..where((o) => o.jobId.equals(jobId))).getSingleOrNull();
    if (existing == null) {
      await db
          .into(db.outbox)
          .insert(
            OutboxCompanion.insert(
              jobId: jobId,
              idempotencyKey: _uuid.v4(),
              nextAttemptAt: _clock(),
              createdAt: _clock(),
            ),
          );
    } else if (freshKey || existing.state == 'dead') {
      // A new edit on a parked item gets a fresh start.
      await (db.update(db.outbox)..where((o) => o.jobId.equals(jobId))).write(
        OutboxCompanion(
          idempotencyKey: Value(
            freshKey ? _uuid.v4() : existing.idempotencyKey,
          ),
          state: const Value('pending'),
          attempts: const Value(0),
          nextAttemptAt: Value(_clock()),
        ),
      );
    }
    // Otherwise the pending entry already covers this edit: the payload is
    // computed at send time, so nothing else to do.
  }

  static Map<String, Object?> _decode(String s) =>
      jsonDecode(s) as Map<String, Object?>;
}
