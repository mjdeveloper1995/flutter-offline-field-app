import 'package:drift/drift.dart';

part 'database.g.dart';

/// Photos and signatures taken on this device. field_sync knows what still
/// has to be uploaded; this remembers sizes and what is done, for the UI.
@DataClassName('FileRow')
class Files extends Table {
  TextColumn get id => text()();
  IntColumn get bytes => integer()();
  BoolColumn get uploaded => boolean().withDefault(const Constant(false))();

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

/// The app's own data. Jobs live in field_sync's store, not here.
@DriftDatabase(tables: [Files, SyncLog])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;

  Future<void> addFile(String id, int bytes) =>
      into(files).insert(FilesCompanion.insert(id: id, bytes: bytes));

  Future<void> markUploaded(String id) =>
      (update(files)..where((f) => f.id.equals(id))).write(
        const FilesCompanion(uploaded: Value(true)),
      );

  Stream<List<FileRow>> watchFiles() => select(files).watch();

  Stream<List<SyncLogRow>> watchLog({int limit = 50}) =>
      (select(syncLog)
            ..orderBy([(l) => OrderingTerm.desc(l.id)])
            ..limit(limit))
          .watch();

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
