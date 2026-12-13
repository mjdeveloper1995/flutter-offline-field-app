import 'dart:convert';

import 'package:field_sync/field_sync.dart';

enum JobStatus {
  todo('To do'),
  inProgress('In progress'),
  done('Done');

  const JobStatus(this.label);
  final String label;

  static JobStatus parse(Object? raw) => switch (raw) {
    'in_progress' => inProgress,
    'done' => done,
    _ => todo,
  };

  String get wire => switch (this) {
    todo => 'todo',
    inProgress => 'in_progress',
    done => 'done',
  };
}

enum Priority { high, normal, low }

/// Where a job stands with the server.
enum SyncState { synced, pending, failed, conflict }

class ChecklistItem {
  const ChecklistItem(this.id, this.label, this.type);
  final String id;
  final String label;
  final String type;

  String get field => 'a.$id';
}

/// A job as the UI sees it: the local fields plus its sync state.
class Job {
  const Job({
    required this.id,
    required this.fields,
    required this.version,
    required this.syncState,
    this.serverCopy,
    this.base = const {},
  });

  final String id;
  final Fields fields;
  final Fields base;
  final int version;
  final SyncState syncState;

  /// Set when [syncState] is [SyncState.conflict].
  final SyncRecord? serverCopy;

  String get title => fields['title'] as String? ?? id;
  String get customer => fields['customer'] as String? ?? '';
  String get site => fields['site'] as String? ?? '';
  String get address => fields['address'] as String? ?? '';
  String get notes => fields['notes'] as String? ?? '';
  JobStatus get status => JobStatus.parse(fields['status']);
  Priority get priority => Priority.values.firstWhere(
    (p) => p.name == fields['priority'],
    orElse: () => Priority.normal,
  );
  DateTime get scheduledAt =>
      DateTime.tryParse(fields['scheduledAt'] as String? ?? '')?.toLocal() ??
      DateTime.fromMillisecondsSinceEpoch(0);
  String? get gps => fields['gps'] as String?;
  String? get signature => fields['signature'] as String?;

  List<ChecklistItem> get checklist => [
    for (final raw in (fields['checklist'] as List? ?? const []))
      if (raw is Map)
        ChecklistItem(
          raw['id'] as String,
          raw['label'] as String,
          raw['type'] as String,
        ),
  ];

  Object? answer(ChecklistItem item) => fields[item.field];

  int get answeredCount =>
      checklist.where((i) => _answered(fields[i.field])).length;

  static bool _answered(Object? v) =>
      v != null &&
      !(v is String && v.trim().isEmpty) &&
      !(v is List && v.isEmpty);

  /// Every photo and signature file this job points to.
  Set<String> get fileIds => {
    for (final item in checklist)
      if (item.type == ItemType.photo)
        ...(fields[item.field] as List? ?? const []).cast<String>(),
    ?signature,
  };

  static Job fromRow({
    required String id,
    required String data,
    required String base,
    required int version,
    required String? conflict,
    required bool hasPending,
    required bool hasFailed,
  }) {
    final server = conflict == null
        ? null
        : SyncRecord.fromJson(jsonDecode(conflict) as Map<String, Object?>);
    return Job(
      id: id,
      fields: jsonDecode(data) as Map<String, Object?>,
      base: jsonDecode(base) as Map<String, Object?>,
      version: version,
      serverCopy: server,
      syncState: server != null
          ? SyncState.conflict
          : hasFailed
          ? SyncState.failed
          : hasPending
          ? SyncState.pending
          : SyncState.synced,
    );
  }
}
