import 'package:field_sync/field_sync.dart';
import 'package:test/test.dart';

void main() {
  group('threeWayMerge', () {
    MergeResult merge(Fields b, Fields l, Fields r) =>
        threeWayMerge(base: b, local: l, remote: r);

    test('no changes on either side keeps base', () {
      final r = merge({'a': 1}, {'a': 1}, {'a': 1});
      expect(r.merged, {'a': 1});
      expect(r.hasConflicts, isFalse);
    });

    test('takes the local change when remote did not touch the field', () {
      final r = merge({'a': 1}, {'a': 2}, {'a': 1});
      expect(r.merged, {'a': 2});
    });

    test('takes the remote change when local did not touch the field', () {
      final r = merge({'a': 1}, {'a': 1}, {'a': 3});
      expect(r.merged, {'a': 3});
    });

    test('different fields changed on each side merge cleanly', () {
      final r = merge(
        {'status': 'todo', 'notes': ''},
        {'status': 'done', 'notes': ''},
        {'status': 'todo', 'notes': 'Gate code 4512'},
      );
      expect(r.merged, {'status': 'done', 'notes': 'Gate code 4512'});
      expect(r.conflicts, isEmpty);
    });

    test('same change on both sides is not a conflict', () {
      final r = merge({'a': 1}, {'a': 5}, {'a': 5});
      expect(r.merged, {'a': 5});
      expect(r.hasConflicts, isFalse);
    });

    test('different changes to the same field are a conflict', () {
      final r = merge({'a': 1}, {'a': 2}, {'a': 3});
      expect(r.conflicts.single.field, 'a');
      expect(r.conflicts.single.base, 1);
      expect(r.conflicts.single.local, 2);
      expect(r.conflicts.single.remote, 3);
      expect(r.merged['a'], 2, reason: 'keeps local until the user picks');
    });

    test('a field added only remotely comes through', () {
      final r = merge({}, {}, {'a.remarks': 'ok'});
      expect(r.merged, {'a.remarks': 'ok'});
    });

    test('a field removed locally stays removed', () {
      final r = merge({'a': 1, 'b': 2}, {'b': 2}, {'a': 1, 'b': 2});
      expect(r.merged, {'b': 2});
    });

    test('remove on one side vs edit on the other is a conflict', () {
      final r = merge({'a': 1}, {}, {'a': 9});
      expect(r.conflicts.single.local, isNull);
      expect(r.conflicts.single.remote, 9);
    });

    test('lists are compared by value', () {
      final r = merge(
        {
          'photos': ['p1'],
        },
        {
          'photos': ['p1', 'p2'],
        },
        {
          'photos': ['p1'],
        },
      );
      expect(r.merged['photos'], ['p1', 'p2']);
      expect(r.hasConflicts, isFalse);
    });

    test('reports several conflicts sorted by field name', () {
      final r = merge({'b': 0, 'a': 0}, {'b': 1, 'a': 1}, {'b': 2, 'a': 2});
      expect(r.conflicts.map((c) => c.field), ['a', 'b']);
    });
  });

  group('diffFields / applyChanges', () {
    test('diff returns only changed fields', () {
      expect(diffFields({'a': 1, 'b': 2}, {'a': 1, 'b': 3}), {'b': 3});
    });

    test('diff marks removed fields as null', () {
      expect(diffFields({'a': 1}, {}), {'a': null});
    });

    test('apply(diff(a, b)) on a gives b', () {
      final a = {
        'x': 1,
        'y': [1, 2],
        'z': 'keep',
      };
      final b = {
        'x': 2,
        'y': [1, 2, 3],
        'w': true,
        'z': 'keep',
      };
      expect(applyChanges(a, diffFields(a, b)), b);
    });

    test('apply with null removes the field', () {
      expect(applyChanges({'a': 1, 'b': 2}, {'a': null}), {'b': 2});
    });
  });
}
