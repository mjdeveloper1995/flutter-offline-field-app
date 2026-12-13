import 'package:collection/collection.dart';

/// Field values are plain JSON values: String, num, bool, null,
/// List or Map of those.
typedef Fields = Map<String, Object?>;

const _deep = DeepCollectionEquality();

/// Deep equality for JSON-like field values.
bool fieldEquals(Object? a, Object? b) => _deep.equals(a, b);

/// A versioned record as the server stores it.
///
/// Every accepted change bumps [version] by one, so a client can tell if
/// the copy it edited is still the latest.
class SyncRecord {
  const SyncRecord({
    required this.id,
    required this.version,
    required this.updatedAt,
    required this.fields,
  });

  factory SyncRecord.fromJson(Map<String, Object?> json) => SyncRecord(
    id: json['id']! as String,
    version: json['version']! as int,
    updatedAt: DateTime.parse(json['updatedAt']! as String),
    fields: Map<String, Object?>.from(json['fields']! as Map),
  );

  final String id;
  final int version;
  final DateTime updatedAt;
  final Fields fields;

  Map<String, Object?> toJson() => {
    'id': id,
    'version': version,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'fields': fields,
  };

  SyncRecord copyWith({int? version, DateTime? updatedAt, Fields? fields}) =>
      SyncRecord(
        id: id,
        version: version ?? this.version,
        updatedAt: updatedAt ?? this.updatedAt,
        fields: fields ?? this.fields,
      );

  @override
  bool operator ==(Object other) =>
      other is SyncRecord &&
      other.id == id &&
      other.version == version &&
      fieldEquals(other.fields, fields);

  @override
  int get hashCode => Object.hash(id, version);

  @override
  String toString() => 'SyncRecord($id v$version $fields)';
}
