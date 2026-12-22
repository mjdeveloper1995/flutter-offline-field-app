import 'package:field_log_demo/field_log_demo.dart';
import 'package:intl/intl.dart';

import '../data/job.dart';

String timeOfDay(DateTime t) => DateFormat('h:mm a').format(t);
String dayLabel(DateTime t, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  return DateFormat('EEE d MMM').format(t);
}

String ago(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inSeconds < 10) return 'just now';
  if (d.inMinutes < 1) return '${d.inSeconds}s ago';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return DateFormat('d MMM, h:mm a').format(t);
}

String inDuration(DateTime t, DateTime now) {
  final d = t.difference(now);
  if (d.inSeconds <= 0) return 'now';
  if (d.inMinutes < 1) return 'in ${d.inSeconds}s';
  return 'in ${d.inMinutes} min';
}

/// Human label for a job field, using the checklist labels where possible.
String fieldLabel(String field, Job job) {
  if (field.startsWith('a.')) {
    final id = field.substring(2);
    for (final item in job.checklist) {
      if (item.id == id) return item.label;
    }
    return id;
  }
  return switch (field) {
    'status' => 'Status',
    'notes' => 'Notes',
    'priority' => 'Priority',
    'scheduledAt' => 'Scheduled time',
    'signature' => 'Signature',
    'gps' => 'GPS location',
    'completedAt' => 'Completed at',
    _ => field[0].toUpperCase() + field.substring(1),
  };
}

/// Human value for a field, for the conflict screen.
String fieldValue(String field, Object? value) {
  if (value == null || (value is String && value.isEmpty)) return '(empty)';
  if (value is bool) return value ? 'Yes' : 'No';
  if (field == 'status') return JobStatus.parse(value).label;
  if (field == 'priority' && value is String) {
    return value[0].toUpperCase() + value.substring(1);
  }
  if (value is List) {
    return value.length == 1 ? '1 photo' : '${value.length} photos';
  }
  if (field == 'scheduledAt' || field == 'completedAt') {
    final t = DateTime.tryParse('$value');
    if (t != null) return DateFormat('d MMM, h:mm a').format(t.toLocal());
  }
  return '$value';
}

bool isPhotoItem(ChecklistItem item) => item.type == ItemType.photo;
