import 'dart:convert';

import 'database.dart';

/// Bumped when the on-disk JSON backup format changes.
const int kBackupSchemaVersion = 1;

/// A full snapshot of the database used for manual export/import sync.
class BackupData {
  final int schemaVersion;
  final DateTime exportedAt;
  final List<Category> categories;
  final List<Task> tasks;

  const BackupData({
    required this.schemaVersion,
    required this.exportedAt,
    required this.categories,
    required this.tasks,
  });
}

/// Result of merging one collection of incoming records into existing ones.
class MergeOutcome<T> {
  final List<T> merged;
  final int inserted;
  final int updated;
  final int skipped;

  const MergeOutcome({
    required this.merged,
    required this.inserted,
    required this.updated,
    required this.skipped,
  });
}

/// Summary of an import for display to the user.
class MergeReport {
  final int categoriesInserted;
  final int categoriesUpdated;
  final int tasksInserted;
  final int tasksUpdated;

  const MergeReport({
    required this.categoriesInserted,
    required this.categoriesUpdated,
    required this.tasksInserted,
    required this.tasksUpdated,
  });

  @override
  String toString() =>
      'Categories: +$categoriesInserted new, $categoriesUpdated updated. '
      'Tasks: +$tasksInserted new, $tasksUpdated updated.';
}

/// Last-write-wins merge keyed by id. Pure and DB-free so it is unit-testable.
///
/// An incoming record replaces an existing one only when its [updatedAtOf] is
/// strictly greater. Tombstones (deleted rows) are ordinary records here: a
/// newer deleted row wins over an older live one, which is how deletions
/// propagate across devices.
MergeOutcome<T> mergeById<T>(
  List<T> existing,
  List<T> incoming, {
  required String Function(T) idOf,
  required int Function(T) updatedAtOf,
}) {
  final byId = {for (final e in existing) idOf(e): e};
  var inserted = 0, updated = 0, skipped = 0;

  for (final inc in incoming) {
    final cur = byId[idOf(inc)];
    if (cur == null) {
      byId[idOf(inc)] = inc;
      inserted++;
    } else if (updatedAtOf(inc) > updatedAtOf(cur)) {
      byId[idOf(inc)] = inc;
      updated++;
    } else {
      skipped++;
    }
  }

  return MergeOutcome(
    merged: byId.values.toList(),
    inserted: inserted,
    updated: updated,
    skipped: skipped,
  );
}

// ---- JSON serialization (pure, testable) ----------------------------------

Map<String, dynamic> _categoryToMap(Category c) => {
      'id': c.id,
      'name': c.name,
      'color': c.color,
      'updatedAt': c.updatedAt,
      'deleted': c.deleted,
    };

Category _categoryFromMap(Map<String, dynamic> m) => Category(
      id: m['id'] as String,
      name: m['name'] as String,
      color: (m['color'] as num).toInt(),
      updatedAt: (m['updatedAt'] as num).toInt(),
      deleted: (m['deleted'] as bool?) ?? false,
    );

Map<String, dynamic> _taskToMap(Task t) => {
      'id': t.id,
      'parentId': t.parentId,
      'categoryId': t.categoryId,
      'title': t.title,
      'predictionReasoning': t.predictionReasoning,
      'probability': t.probability,
      'predictedAt': t.predictedAt,
      'createdAt': t.createdAt,
      'dueAt': t.dueAt,
      'status': t.status,
      'outcome': t.outcome,
      'resolvedAt': t.resolvedAt,
      'outcomeNotes': t.outcomeNotes,
      'sortIndex': t.sortIndex,
      'updatedAt': t.updatedAt,
      'deleted': t.deleted,
    };

Task _taskFromMap(Map<String, dynamic> m) => Task(
      id: m['id'] as String,
      parentId: m['parentId'] as String?,
      categoryId: m['categoryId'] as String?,
      title: m['title'] as String,
      predictionReasoning: m['predictionReasoning'] as String?,
      probability: (m['probability'] as num).toDouble(),
      predictedAt: (m['predictedAt'] as num).toInt(),
      createdAt: (m['createdAt'] as num).toInt(),
      dueAt: (m['dueAt'] as num).toInt(),
      status: (m['status'] as String?) ?? 'open',
      outcome: m['outcome'] as bool?,
      resolvedAt: (m['resolvedAt'] as num?)?.toInt(),
      outcomeNotes: m['outcomeNotes'] as String?,
      sortIndex: (m['sortIndex'] as num?)?.toInt() ?? 0,
      updatedAt: (m['updatedAt'] as num).toInt(),
      deleted: (m['deleted'] as bool?) ?? false,
    );

/// Encode [data] as a pretty-printed JSON string suitable for a `.json` file.
String encodeBackup(BackupData data) {
  final map = {
    'schemaVersion': data.schemaVersion,
    'exportedAt': data.exportedAt.toIso8601String(),
    'categories': data.categories.map(_categoryToMap).toList(),
    'tasks': data.tasks.map(_taskToMap).toList(),
  };
  return const JsonEncoder.withIndent('  ').convert(map);
}

/// Parse a backup JSON string produced by [encodeBackup].
BackupData decodeBackup(String jsonString) {
  final map = json.decode(jsonString) as Map<String, dynamic>;
  return BackupData(
    schemaVersion: (map['schemaVersion'] as num?)?.toInt() ?? 1,
    exportedAt:
        DateTime.tryParse(map['exportedAt'] as String? ?? '') ?? DateTime.now(),
    categories: ((map['categories'] as List?) ?? const [])
        .map((e) => _categoryFromMap(e as Map<String, dynamic>))
        .toList(),
    tasks: ((map['tasks'] as List?) ?? const [])
        .map((e) => _taskFromMap(e as Map<String, dynamic>))
        .toList(),
  );
}

// ---- Database-backed export / import --------------------------------------

/// Snapshot the whole database (including tombstones) into a [BackupData].
Future<BackupData> exportDatabase(AppDatabase db) async {
  return BackupData(
    schemaVersion: kBackupSchemaVersion,
    exportedAt: DateTime.now(),
    categories: await db.allCategoriesForExport(),
    tasks: await db.allTasksForExport(),
  );
}

/// Merge [data] into [db] using last-write-wins, and return a [MergeReport].
Future<MergeReport> importIntoDatabase(AppDatabase db, BackupData data) async {
  final existingCats = await db.allCategoriesForExport();
  final catMerge = mergeById<Category>(
    existingCats,
    data.categories,
    idOf: (c) => c.id,
    updatedAtOf: (c) => c.updatedAt,
  );

  final existingTasks = await db.allTasksForExport();
  final taskMerge = mergeById<Task>(
    existingTasks,
    data.tasks,
    idOf: (t) => t.id,
    updatedAtOf: (t) => t.updatedAt,
  );

  await db.transaction(() async {
    for (final c in data.categories) {
      final cur = await db.getCategoryById(c.id);
      if (cur == null || c.updatedAt > cur.updatedAt) {
        await db.upsertCategory(c);
      }
    }
    for (final t in data.tasks) {
      final cur = await db.getTaskById(t.id);
      if (cur == null || t.updatedAt > cur.updatedAt) {
        await db.upsertTask(t);
      }
    }
  });

  return MergeReport(
    categoriesInserted: catMerge.inserted,
    categoriesUpdated: catMerge.updated,
    tasksInserted: taskMerge.inserted,
    tasksUpdated: taskMerge.updated,
  );
}
