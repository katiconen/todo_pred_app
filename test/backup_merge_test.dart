import 'package:flutter_test/flutter_test.dart';
import 'package:todo_pred_app/data/backup.dart';
import 'package:todo_pred_app/data/database.dart';

Task _task({
  required String id,
  String? parentId,
  String? categoryId,
  String title = 'Task',
  double probability = 0.5,
  String status = 'open',
  bool? outcome,
  String? outcomeNotes,
  required int updatedAt,
  bool deleted = false,
}) {
  return Task(
    id: id,
    parentId: parentId,
    categoryId: categoryId,
    title: title,
    predictionReasoning: null,
    probability: probability,
    predictedAt: 1000,
    createdAt: 1000,
    dueAt: 2000,
    status: status,
    outcome: outcome,
    resolvedAt: outcome == null ? null : updatedAt,
    outcomeNotes: outcomeNotes,
    sortIndex: 0,
    updatedAt: updatedAt,
    deleted: deleted,
  );
}

Category _cat(String id, String name, int updatedAt, {bool deleted = false}) {
  return Category(
    id: id,
    name: name,
    color: 0xFF4F46E5,
    updatedAt: updatedAt,
    deleted: deleted,
  );
}

void main() {
  group('mergeById (last-write-wins)', () {
    test('inserts records that do not exist yet', () {
      final existing = [_cat('a', 'Alpha', 10)];
      final incoming = [_cat('b', 'Beta', 5)];
      final out = mergeById(existing, incoming,
          idOf: (c) => c.id, updatedAtOf: (c) => c.updatedAt);
      expect(out.inserted, 1);
      expect(out.updated, 0);
      expect(out.merged.length, 2);
    });

    test('newer updatedAt overwrites older', () {
      final existing = [_cat('a', 'Old name', 10)];
      final incoming = [_cat('a', 'New name', 20)];
      final out = mergeById(existing, incoming,
          idOf: (c) => c.id, updatedAtOf: (c) => c.updatedAt);
      expect(out.updated, 1);
      expect(out.merged.single.name, 'New name');
    });

    test('older or equal updatedAt is skipped', () {
      final existing = [_cat('a', 'Keep', 20)];
      final incoming = [_cat('a', 'Stale', 20)];
      final out = mergeById(existing, incoming,
          idOf: (c) => c.id, updatedAtOf: (c) => c.updatedAt);
      expect(out.skipped, 1);
      expect(out.merged.single.name, 'Keep');
    });

    test('a newer tombstone propagates a deletion', () {
      final existing = [_task(id: 't1', title: 'Live', updatedAt: 10)];
      final incoming = [
        _task(id: 't1', title: 'Live', updatedAt: 20, deleted: true)
      ];
      final out = mergeById(existing, incoming,
          idOf: (t) => t.id, updatedAtOf: (t) => t.updatedAt);
      expect(out.updated, 1);
      expect(out.merged.single.deleted, isTrue);
    });
  });

  group('encode/decode backup', () {
    test('round-trips categories and tasks losslessly', () {
      final data = BackupData(
        schemaVersion: kBackupSchemaVersion,
        exportedAt: DateTime.parse('2026-07-23T12:00:00.000'),
        categories: [_cat('c1', 'Work', 100)],
        tasks: [
          _task(
            id: 't1',
            categoryId: 'c1',
            title: 'Ship it',
            probability: 0.7,
            status: 'resolved',
            outcome: true,
            outcomeNotes: 'Faster than expected',
            updatedAt: 200,
          ),
          _task(id: 't2', parentId: 't1', title: 'Subtask', updatedAt: 150),
        ],
      );

      final decoded = decodeBackup(encodeBackup(data));

      expect(decoded.schemaVersion, kBackupSchemaVersion);
      expect(decoded.categories.single, _cat('c1', 'Work', 100));
      expect(decoded.tasks.length, 2);
      expect(decoded.tasks.first.outcome, isTrue);
      expect(decoded.tasks.first.outcomeNotes, 'Faster than expected');
      expect(decoded.tasks[1].parentId, 't1');
    });
  });
}
