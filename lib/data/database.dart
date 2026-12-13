import 'package:drift/drift.dart';

part 'database.g.dart';

/// Jobs as the device knows them.
///
/// [data] is what the user sees and edits. [base] is the last copy the
/// server confirmed, at [version]. The difference between the two is
/// exactly what still has to be pushed, so edits never get lost.
@DataClassName('JobRow')
class Jobs extends Table {
  TextColumn get id => text()();
  TextColumn get data => text()();
  TextColumn get base => text()();
  IntColumn get version => integer()();

  /// Server copy that clashed with local edits, waiting for the user.
  TextColumn get conflict => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// One pending push per job. The payload is worked out at send time as
/// diff(base, data), so many quick edits collapse into a single request.
@DataClassName('OutboxRow')
class Outbox extends Table {
  TextColumn get jobId => text()();
  TextColumn get idempotencyKey => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime()();

  /// `pending` or `dead` (gave up after too many attempts).
  TextColumn get state => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {jobId};
}

/// Photos and signatures waiting to be uploaded. A job is only pushed
/// once every file it points to is on the server.
@DataClassName('UploadRow')
class Uploads extends Table {
  TextColumn get id => text()();
  TextColumn get jobId => text()();
  IntColumn get bytes => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextAttemptAt => dateTime()();

  /// `pending`, `done` or `dead`.
  TextColumn get state => text().withDefault(const Constant('pending'))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// What the sync engine did, shown on the Sync screen.
@DataClassName('SyncLogRow')
class SyncLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get at => dateTime()();

  /// `info`, `ok`, `warn` or `error`.
  TextColumn get level => text()();
  TextColumn get message => text()();
}

class Meta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Jobs, Outbox, Uploads, SyncLog, Meta])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  Future<String?> readMeta(String key) async {
    final row = await (select(
      meta,
    )..where((m) => m.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> writeMeta(String key, String value) =>
      into(meta)
          .insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));

  Future<void> log(String level, String message, DateTime at) async {
    await into(
      syncLog,
    ).insert(SyncLogCompanion.insert(at: at, level: level, message: message));
    // Keep the log small.
    await customStatement(
      'DELETE FROM sync_log WHERE id NOT IN '
      '(SELECT id FROM sync_log ORDER BY id DESC LIMIT 200)',
    );
  }
}
