import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../domain/calibration.dart';

/// The single app-wide database instance.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Active categories, kept live via drift's stream queries.
final categoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(databaseProvider).watchCategories();
});

/// Active tasks (open + resolved, excluding tombstones).
final tasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(databaseProvider).watchActiveTasks();
});

/// Number of buckets used for the calibration curve (user-adjustable).
class BinCount extends Notifier<int> {
  @override
  int build() => 10;

  void setCount(int value) => state = value;
}

final binCountProvider = NotifierProvider<BinCount, int>(BinCount.new);

/// Calibration + scoring derived from the resolved tasks and current bin count.
final calibrationProvider = Provider<CalibrationResult?>((ref) {
  final binCount = ref.watch(binCountProvider);
  final tasks = ref.watch(tasksProvider).asData?.value;
  if (tasks == null) return null;

  final resolved = tasks
      .where((t) => t.status == 'resolved' && t.outcome != null)
      .map((t) =>
          ResolvedPrediction(probability: t.probability, outcome: t.outcome!))
      .toList();

  return computeCalibration(resolved, binCount: binCount);
});
