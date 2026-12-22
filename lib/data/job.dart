import 'package:field_log_demo/field_log_demo.dart';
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

class ChecklistItem {
  const ChecklistItem(this.id, this.label, this.type);
  final String id;
  final String label;
  final String type;

  String get field => 'a.$id';
}

/// A job as the UI sees it: a synced record with typed fields.
class Job {
  const Job(this.record);

  final SyncedRecord record;

  String get id => record.id;
  Fields get fields => record.fields;
  SyncState get syncState => record.state;
  RecordConflict? get conflict => record.conflict;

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
}
