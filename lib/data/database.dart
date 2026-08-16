import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

/// User-defined grouping for tasks (flat, not nested).
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get color => integer()();

  /// Epoch millis of the last local write; drives last-write-wins on merge.
  IntColumn get updatedAt => integer()();

  /// Tombstone flag so deletions propagate through export/import.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// A todo item that is also a forecast: [probability] is the predicted chance
/// of completing it by [dueAt]; [outcome] records what actually happened.
class Tasks extends Table {
  TextColumn get id => text()();

  /// Parent task for hierarchical nesting (null = top level).
  TextColumn get parentId => text().nullable()();
  TextColumn get categoryId => text().nullable()();

  TextColumn get title => text()();

  /// Optional pre-resolution notes explaining the forecast.
  TextColumn get predictionReasoning => text().nullable()();

  /// Forecast probability of success, in [0, 1].
  RealColumn get probability => real()();
  IntColumn get predictedAt => integer()();

  IntColumn get createdAt => integer()();

  /// Deadline / end of the forecast window (epoch millis).
  IntColumn get dueAt => integer()();

  /// 'open' or 'resolved'.
  TextColumn get status => text().withDefault(const Constant('open'))();

  /// Whether the task was completed. Null until resolved.
  BoolColumn get outcome => boolean().nullable()();
  IntColumn get resolvedAt => integer().nullable()();

  /// Optional post-resolution notes (what happened / anything unexpected).
  TextColumn get outcomeNotes => text().nullable()();

  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Categories, Tasks])
class AppDatabase extends _$AppDatabase {
  /// Pass an explicit [executor] (e.g. `NativeDatabase.memory()`) for tests;
  /// defaults to an on-disk file in the app documents directory.
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  // ---- Categories ---------------------------------------------------------

  /// Active (non-deleted) categories, alphabetical, as a reactive stream.
  Stream<List<Category>> watchCategories() {
    return (select(categories)
          ..where((c) => c.deleted.equals(false))
          ..orderBy([(c) => OrderingTerm(expression: c.name)]))
        .watch();
  }

  /// Every category row including tombstones — used for backup export.
  Future<List<Category>> allCategoriesForExport() => select(categories).get();

  Future<Category?> getCategoryById(String id) =>
      (select(categories)..where((c) => c.id.equals(id))).getSingleOrNull();

  Future<void> upsertCategory(Category row) =>
      into(categories).insertOnConflictUpdate(row);

  Future<void> softDeleteCategory(String id) {
    return (update(categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  // ---- Tasks --------------------------------------------------------------

  /// Active (non-deleted) tasks as a reactive stream. Includes both open and
  /// resolved tasks; callers filter by [Task.status] as needed.
  Stream<List<Task>> watchActiveTasks() {
    return (select(tasks)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm(expression: t.sortIndex),
            (t) => OrderingTerm(expression: t.dueAt),
          ]))
        .watch();
  }

  Future<List<Task>> allTasksForExport() => select(tasks).get();

  Future<Task?> getTaskById(String id) =>
      (select(tasks)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> upsertTask(Task row) => into(tasks).insertOnConflictUpdate(row);

  Future<void> saveTaskCompanion(TasksCompanion companion) =>
      into(tasks).insertOnConflictUpdate(companion);

  Future<void> softDeleteTask(String id) {
    return (update(tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  /// Resolve a task: record the [outcome], optional [notes], and timestamps.
  Future<void> resolveTask(String id, bool outcome, String? notes) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (update(tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(
        status: const Value('resolved'),
        outcome: Value(outcome),
        outcomeNotes: Value(notes),
        resolvedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Move a resolved task back to open (clears the outcome).
  Future<void> reopenTask(String id) {
    return (update(tasks)..where((t) => t.id.equals(id))).write(
      TasksCompanion(
        status: const Value('open'),
        outcome: const Value(null),
        outcomeNotes: const Value(null),
        resolvedAt: const Value(null),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'calibratodo.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
