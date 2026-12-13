import 'record.dart';

/// One field that both sides changed to different values.
class FieldConflict {
  const FieldConflict({
    required this.field,
    required this.base,
    required this.local,
    required this.remote,
  });

  final String field;
  final Object? base;
  final Object? local;
  final Object? remote;

  @override
  String toString() => 'FieldConflict($field: $local vs $remote)';
}

class MergeResult {
  const MergeResult(this.merged, this.conflicts);

  /// Every field that could be merged on its own. For conflicting fields
  /// this holds the local value until the user picks a side.
  final Fields merged;
  final List<FieldConflict> conflicts;

  bool get hasConflicts => conflicts.isNotEmpty;
}

/// Field-level three-way merge.
///
/// [base] is the last server copy both sides started from. For each field:
/// - only one side changed it: take that side
/// - both changed it to the same value: take it
/// - both changed it differently: report a [FieldConflict]
///
/// A missing key and a `null` value mean the same thing.
MergeResult threeWayMerge({
  required Fields base,
  required Fields local,
  required Fields remote,
}) {
  final keys = {...base.keys, ...local.keys, ...remote.keys};
  final merged = <String, Object?>{};
  final conflicts = <FieldConflict>[];
  for (final key in keys.toList()..sort()) {
    final b = base[key], l = local[key], r = remote[key];
    final localChanged = !fieldEquals(b, l);
    final remoteChanged = !fieldEquals(b, r);
    Object? value;
    if (!localChanged) {
      value = r;
    } else if (!remoteChanged || fieldEquals(l, r)) {
      value = l;
    } else {
      conflicts.add(FieldConflict(field: key, base: b, local: l, remote: r));
      value = l;
    }
    if (value != null) merged[key] = value;
  }
  return MergeResult(merged, conflicts);
}

/// The fields that differ between [from] and [to], with the values from
/// [to]. A removed field comes out as `null`.
Fields diffFields(Fields from, Fields to) {
  final changes = <String, Object?>{};
  for (final key in {...from.keys, ...to.keys}) {
    if (!fieldEquals(from[key], to[key])) changes[key] = to[key];
  }
  return changes;
}

/// Applies [changes] on top of [fields]. A `null` value removes the field.
Fields applyChanges(Fields fields, Fields changes) {
  final out = Map<String, Object?>.of(fields);
  changes.forEach((key, value) {
    if (value == null) {
      out.remove(key);
    } else {
      out[key] = value;
    }
  });
  return out;
}
