import 'dart:async';

import 'package:field_sync/field_sync.dart';

import '../data/database.dart';

/// Writes what the sync engine does to the log on the Sync screen, and
/// remembers which files were uploaded.
class SyncLogger {
  SyncLogger(FieldSync sync, this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    _events = sync.events.listen(_onEvent);
    _statuses = sync.statusChanges.listen(_onStatus);
  }

  final AppDatabase db;
  final DateTime Function() _clock;
  late final StreamSubscription<void> _events;
  late final StreamSubscription<void> _statuses;

  /// So a long offline stretch adds one line, not one per pass.
  bool _loggedOffline = false;

  Future<void> _onEvent(SyncEvent event) async {
    switch (event) {
      case ChangePushed() || ChangePulled():
        break;
      case FileUploaded(:final fileId):
        await db.markUploaded(fileId);
      case ChangesMerged(:final ref):
        await _log('info', '${ref.id}: merged server changes automatically');
      case ConflictFound(:final ref):
        await _log('warn', '${ref.id}: changed here and on the server');
      case AttemptFailed(:final ref, :final error, :final attempts):
        await _log(
          event.gaveUp ? 'error' : 'warn',
          event.gaveUp
              ? '${ref.id}: gave up after $attempts tries ($error)'
              : '${ref.id}: $error, retry #$attempts scheduled',
        );
    }
  }

  Future<void> _onStatus(SyncStatus status) async {
    final report = status.lastReport;
    if (status.isSyncing || report == null) return;
    if (report.unavailable != null) {
      if (_loggedOffline) return;
      _loggedOffline = true;
      await _log(
        'warn',
        'Offline. Changes stay queued and go out when the network is back.',
      );
      return;
    }
    _loggedOffline = false;
    if (report.uploaded + report.pushed + report.pulled + report.merged > 0) {
      await _log(
        report.isComplete ? 'ok' : 'warn',
        'Sync done: uploaded ${report.uploaded}, pushed ${report.pushed}, '
        'pulled ${report.pulled + report.merged}',
      );
    }
  }

  Future<void> _log(String level, String message) =>
      db.log(level, message, _clock());

  void dispose() {
    unawaited(_events.cancel());
    unawaited(_statuses.cancel());
  }
}
