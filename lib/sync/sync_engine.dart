import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:field_sync/field_sync.dart';
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/file_store.dart';
import 'sync_api.dart';

class SyncReport {
  int uploaded = 0;
  int pushed = 0;
  int pulled = 0;
  int autoMerged = 0;
  int conflicts = 0;
  int failed = 0;
  bool offline = false;

  /// Something was ready to send but there was no connection.
  bool waiting = false;

  bool get didSomething =>
      uploaded + pushed + pulled + autoMerged + conflicts + failed > 0;

  @override
  String toString() =>
      'uploaded $uploaded, pushed $pushed, pulled $pulled, '
      'merged $autoMerged, conflicts $conflicts, failed $failed';
}

/// One sync pass: upload files, push local edits, pull server changes.
///
/// Every step is safe to interrupt. Nothing is marked done until the
/// server confirmed it, and every retry reuses the same idempotency key.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.api,
    required this.files,
    Backoff? backoff,
    DateTime Function()? clock,
  }) : backoff = backoff ?? Backoff(),
       _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final SyncApi api;
  final FileStore files;
  final Backoff backoff;
  final DateTime Function() _clock;
  static const _uuid = Uuid();
  static const cursorKey = 'cursor';

  Future<SyncReport>? _running;

  /// So a long offline stretch adds one line to the log, not one per pass.
  bool _loggedOffline = false;

  /// Runs a sync pass, or joins the one already running.
  Future<SyncReport> run() =>
      _running ??= _run().whenComplete(() => _running = null);

  Future<SyncReport> _run() async {
    final report = SyncReport();
    await _uploadFiles(report);
    if (!report.offline) await _pushJobs(report);
    if (!report.offline) await _pull(report);
    if (report.offline) {
      if (report.waiting && !_loggedOffline) {
        _loggedOffline = true;
        await db.log(
          'warn',
          'Offline. Changes stay queued and go out when the network is back.',
          _clock(),
        );
      }
      return report;
    }
    _loggedOffline = false;
    if (report.didSomething) {
      await db.log(
        report.failed > 0 ? 'warn' : 'ok',
        'Sync done: $report',
        _clock(),
      );
    }
    return report;
  }

  /// When the next retry is due, so the scheduler can wake up for it.
  Future<DateTime?> nextRetryAt() async {
    final out = await (db.select(
      db.outbox,
    )..where((o) => o.state.equals('pending'))).get();
    final up = await (db.select(
      db.uploads,
    )..where((u) => u.state.equals('pending'))).get();
    final times = [
      for (final o in out) o.nextAttemptAt,
      for (final u in up) u.nextAttemptAt,
    ];
    if (times.isEmpty) return null;
    return times.reduce((a, b) => a.isBefore(b) ? a : b);
  }

  // ---------------------------------------------------------------- uploads

  Future<void> _uploadFiles(SyncReport report) async {
    final due =
        await (db.select(db.uploads)..where(
              (u) =>
                  u.state.equals('pending') &
                  u.nextAttemptAt.isSmallerOrEqualValue(_clock()),
            ))
            .get();
    for (final upload in due) {
      try {
        final bytes = await files.read(upload.id);
        await api.uploadFile(upload.id, bytes);
        await (db.update(
          db.uploads,
        )..where((u) => u.id.equals(upload.id))).write(
          const UploadsCompanion(state: Value('done'), lastError: Value(null)),
        );
        report.uploaded++;
      } on NoConnectionException {
        // Not the upload's fault: leave it due for when the network is back.
        report.offline = true;
        report.waiting = true;
        return;
      } on TransientSyncException catch (e) {
        await _uploadFailed(upload, e.message, report);
      } on Exception catch (e) {
        await _uploadFailed(upload, e.toString(), report, permanent: true);
      }
    }
  }

  Future<void> _uploadFailed(
    UploadRow upload,
    String error,
    SyncReport report, {
    bool permanent = false,
  }) async {
    final attempts = upload.attempts + 1;
    final dead = permanent || backoff.isExhausted(attempts);
    await (db.update(db.uploads)..where((u) => u.id.equals(upload.id))).write(
      UploadsCompanion(
        attempts: Value(attempts),
        lastError: Value(error),
        state: Value(dead ? 'dead' : 'pending'),
        nextAttemptAt: Value(_clock().add(backoff.delayFor(attempts))),
      ),
    );
    report.failed++;
  }

  // ------------------------------------------------------------------- push

  Future<void> _pushJobs(SyncReport report) async {
    final due =
        await (db.select(db.outbox)
              ..where(
                (o) =>
                    o.state.equals('pending') &
                    o.nextAttemptAt.isSmallerOrEqualValue(_clock()),
              )
              ..orderBy([(o) => OrderingTerm(expression: o.createdAt)]))
            .get();

    final pendingUploads = {
      for (final u in await (db.select(
        db.uploads,
      )..where((u) => u.state.isNotValue('done'))).get())
        u.id,
    };

    for (final entry in due) {
      final job = await (db.select(
        db.jobs,
      )..where((j) => j.id.equals(entry.jobId))).getSingleOrNull();
      if (job == null) {
        await _dropEntry(entry.jobId);
        continue;
      }
      // Waiting for the user to resolve a conflict.
      if (job.conflict != null) continue;

      final data = _decode(job.data);
      final base = _decode(job.base);

      // Never point the server at a photo it doesn't have yet.
      final referenced = _fileRefs(data);
      if (referenced.any(pendingUploads.contains)) continue;

      final changes = diffFields(base, data);
      if (changes.isEmpty) {
        await _dropEntry(entry.jobId);
        continue;
      }

      final PushResult result;
      try {
        result = await api.push(
          PushRequest(
            id: job.id,
            baseVersion: job.version,
            changes: changes,
            idempotencyKey: entry.idempotencyKey,
          ),
        );
      } on NoConnectionException {
        // Not the edit's fault: leave it due for when the network is back.
        report.offline = true;
        report.waiting = true;
        return;
      } on TransientSyncException catch (e) {
        await _pushFailed(entry, e.message, report);
        continue;
      } on PermanentSyncException catch (e) {
        await _pushFailed(entry, e.message, report, permanent: true);
        continue;
      }

      switch (result) {
        case PushAccepted(:final record):
          report.pushed++;
          await _accepted(job.id, record);
        case PushConflict(:final record):
          await _conflictOnPush(job.id, record, report);
      }
    }
  }

  Future<void> _accepted(String jobId, SyncRecord record) =>
      db.transaction(() async {
        // Re-read: the user may have edited while the request was in flight.
        final job = await (db.select(
          db.jobs,
        )..where((j) => j.id.equals(jobId))).getSingle();
        final data = _decode(job.data);
        // A replayed answer can be older than what a pull already brought in.
        if (record.version < job.version) {
          await _resetEntry(jobId);
          return;
        }
        await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
          JobsCompanion(
            base: Value(jsonEncode(record.fields)),
            version: Value(record.version),
          ),
        );
        if (diffFields(record.fields, data).isEmpty) {
          await _dropEntry(jobId);
        } else {
          // Newer edits are left: push them as a new request.
          await _resetEntry(jobId);
        }
      });

  Future<void> _conflictOnPush(
    String jobId,
    SyncRecord server,
    SyncReport report,
  ) => db.transaction(() async {
    final applied = await _mergeIn(jobId, server, report);
    if (applied) await _resetEntry(jobId);
  });

  Future<void> _pushFailed(
    OutboxRow entry,
    String error,
    SyncReport report, {
    bool permanent = false,
  }) async {
    final attempts = entry.attempts + 1;
    final dead = permanent || backoff.isExhausted(attempts);
    await (db.update(
      db.outbox,
    )..where((o) => o.jobId.equals(entry.jobId))).write(
      OutboxCompanion(
        attempts: Value(attempts),
        lastError: Value(error),
        state: Value(dead ? 'dead' : 'pending'),
        nextAttemptAt: Value(_clock().add(backoff.delayFor(attempts))),
      ),
    );
    await db.log(
      dead ? 'error' : 'warn',
      dead
          ? '${entry.jobId}: gave up after $attempts tries ($error)'
          : '${entry.jobId}: $error, retry #$attempts scheduled',
      _clock(),
    );
    report.failed++;
  }

  // ------------------------------------------------------------------- pull

  Future<void> _pull(SyncReport report) async {
    final cursor = int.tryParse(await db.readMeta(cursorKey) ?? '') ?? 0;
    final PullResponse response;
    try {
      response = await api.pull(cursor);
    } on NoConnectionException {
      report.offline = true;
      return;
    } on TransientSyncException {
      return;
    } on PermanentSyncException {
      return;
    }

    await db.transaction(() async {
      for (final record in response.records) {
        final job = await (db.select(
          db.jobs,
        )..where((j) => j.id.equals(record.id))).getSingleOrNull();
        if (job == null) {
          final json = jsonEncode(record.fields);
          await db
              .into(db.jobs)
              .insert(
                JobsCompanion.insert(
                  id: record.id,
                  data: json,
                  base: json,
                  version: record.version,
                  updatedAt: _clock(),
                ),
              );
          report.pulled++;
        } else if (record.version > job.version &&
            record.version > _conflictVersion(job.conflict)) {
          final applied = await _mergeIn(record.id, record, report);
          // Base moved, so any queued push is a new request now.
          if (applied) await _resetEntry(record.id);
          report.pulled++;
        }
      }
      await db.writeMeta(cursorKey, '${response.cursor}');
    });
  }

  // ------------------------------------------------------------------ merge

  /// Brings a newer server copy into a local job. Returns false when the
  /// user has to resolve a conflict first.
  Future<bool> _mergeIn(
    String jobId,
    SyncRecord server,
    SyncReport report,
  ) async {
    final job = await (db.select(
      db.jobs,
    )..where((j) => j.id.equals(jobId))).getSingle();
    final base = _decode(job.base);
    final local = _decode(job.data);
    final dirty = diffFields(base, local).isNotEmpty;

    if (!dirty) {
      final json = jsonEncode(server.fields);
      await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
        JobsCompanion(
          data: Value(json),
          base: Value(json),
          version: Value(server.version),
          conflict: const Value(null),
        ),
      );
      return true;
    }

    final result = threeWayMerge(
      base: base,
      local: local,
      remote: server.fields,
    );
    if (result.hasConflicts) {
      await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
        JobsCompanion(conflict: Value(jsonEncode(server.toJson()))),
      );
      report.conflicts++;
      await db.log(
        'warn',
        '$jobId: conflict on ${result.conflicts.map((c) => _label(c.field)).join(', ')}',
        _clock(),
      );
      return false;
    }

    await (db.update(db.jobs)..where((j) => j.id.equals(jobId))).write(
      JobsCompanion(
        data: Value(jsonEncode(result.merged)),
        base: Value(jsonEncode(server.fields)),
        version: Value(server.version),
        conflict: const Value(null),
      ),
    );
    report.autoMerged++;
    await db.log(
      'info',
      '$jobId: merged server changes automatically',
      _clock(),
    );
    return true;
  }

  // ---------------------------------------------------------------- helpers

  Future<void> _dropEntry(String jobId) =>
      (db.delete(db.outbox)..where((o) => o.jobId.equals(jobId))).go();

  Future<void> _resetEntry(String jobId) async {
    await (db.update(db.outbox)..where((o) => o.jobId.equals(jobId))).write(
      OutboxCompanion(
        idempotencyKey: Value(_uuid.v4()),
        attempts: const Value(0),
        state: const Value('pending'),
        lastError: const Value(null),
        nextAttemptAt: Value(_clock()),
      ),
    );
  }

  static Set<String> _fileRefs(Fields data) => {
    for (final e in data.entries)
      if (e.key.startsWith('a.') && e.value is List)
        ...(e.value as List).whereType<String>()
      else if (e.key == 'signature' && e.value is String)
        e.value as String,
  };

  static int _conflictVersion(String? conflict) => conflict == null
      ? 0
      : (jsonDecode(conflict) as Map<String, Object?>)['version']! as int;

  static String _label(String field) =>
      field.startsWith('a.') ? field.substring(2) : field;

  static Map<String, Object?> _decode(String s) =>
      jsonDecode(s) as Map<String, Object?>;
}
