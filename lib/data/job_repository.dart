import 'dart:typed_data';

import 'package:field_log_demo/field_log_demo.dart';
import 'package:field_sync/field_sync.dart';

import 'database.dart';
import 'file_store.dart';
import 'job.dart';

/// Reads and writes jobs. Everything goes through field_sync, which saves
/// locally first and syncs in the background.
class JobRepository {
  JobRepository(this.sync, this.db, this.files);

  final FieldSync sync;
  final AppDatabase db;
  final FileStore files;

  SyncCollection get _jobs => sync.collection(jobsCollection);

  Stream<List<Job>> watchJobs() => _jobs.watchAll().map(
    (records) =>
        [for (final r in records) Job(r)]
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt)),
  );

  Stream<Job?> watchJob(String id) =>
      _jobs.watch(id).map((r) => r == null ? null : Job(r));

  Future<Job?> getJob(String id) async {
    final record = await _jobs.get(id);
    return record == null ? null : Job(record);
  }

  /// Applies [changes] to a job. A `null` value removes the field.
  Future<void> update(String jobId, Fields changes) => _jobs.update(
    jobId,
    {
      for (final e in changes.entries)
        if (e.value != null) e.key: e.value,
    },
    remove: [
      for (final e in changes.entries)
        if (e.value == null) e.key,
    ],
  );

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
    await db.addFile(id, bytes.length);
    // Read and write in one transaction, or two photos added at once could
    // drop one of them from the list.
    await sync.store.transaction(() async {
      final Object value;
      if (append) {
        final job = await _jobs.get(jobId);
        value = [...?(job?.fields[field] as List?), id];
      } else {
        value = id;
      }
      await _jobs.update(jobId, {field: value}, files: [id]);
    });
    return id;
  }

  /// Resolves a conflict. [useServer] lists the conflicting fields where
  /// the user picked the server value; the rest keep the local value.
  ///
  /// Throws a [StaleConflictException] if the job changed in the meantime.
  Future<void> resolveConflict(
    RecordConflict conflict,
    Set<String> useServer,
  ) => sync.resolve(conflict, {
    for (final c in conflict.fields)
      c.field: useServer.contains(c.field) ? Choice.remote : Choice.local,
  });
}
