import 'dart:math' as math;

/// A single resolved prediction used for scoring/calibration.
///
/// [probability] is the forecast in [0, 1]; [outcome] is whether the task was
/// actually completed. This type is deliberately free of any Flutter/DB imports
/// so the scoring logic can be unit-tested in isolation.
class ResolvedPrediction {
  final double probability;
  final bool outcome;

  const ResolvedPrediction({required this.probability, required this.outcome});
}

/// One point on the reliability diagram (calibration curve).
class CalibrationBin {
  /// Inclusive lower / exclusive upper edge of the probability bucket, e.g.
  /// 0.0..0.1. The topmost bin also includes exactly 1.0.
  final double lowerEdge;
  final double upperEdge;

  /// Number of predictions that fell in this bin.
  final int count;

  /// Mean forecast probability among predictions in this bin. `null` when empty.
  final double? meanPredicted;

  /// Observed completion rate (fraction with outcome == true). `null` when empty.
  final double? observedRate;

  const CalibrationBin({
    required this.lowerEdge,
    required this.upperEdge,
    required this.count,
    required this.meanPredicted,
    required this.observedRate,
  });

  double get center => (lowerEdge + upperEdge) / 2;
}

/// Aggregate calibration + scoring result for a set of resolved predictions.
class CalibrationResult {
  final List<CalibrationBin> bins;

  /// Total number of resolved predictions scored.
  final int total;

  /// Mean logarithmic loss (a.k.a. log score / binary cross-entropy).
  /// Lower is better. `null` when there is nothing to score.
  final double? logLoss;

  /// Mean forecast probability across all predictions. `null` when empty.
  final double? meanConfidence;

  /// Observed overall completion rate across all predictions. `null` when empty.
  final double? overallRate;

  const CalibrationResult({
    required this.bins,
    required this.total,
    required this.logLoss,
    required this.meanConfidence,
    required this.overallRate,
  });
}

/// Probabilities are clamped to this margin before taking logs, so a confident
/// (0% / 100%) prediction that turns out wrong yields a large *finite* penalty
/// instead of infinity.
const double kLogLossEpsilon = 1e-6;

/// Per-prediction logarithmic loss: -(y*ln(p) + (1-y)*ln(1-p)).
double logLossOf(double probability, bool outcome) {
  final p = probability.clamp(kLogLossEpsilon, 1 - kLogLossEpsilon);
  return outcome ? -math.log(p) : -math.log(1 - p);
}

/// Compute calibration bins + summary scores for [predictions].
///
/// [binCount] is the number of equal-width probability buckets on [0, 1]
/// (default 10 = deciles). Empty input yields empty/`null` fields rather than
/// throwing, so the UI can render an "add more data" state.
CalibrationResult computeCalibration(
  List<ResolvedPrediction> predictions, {
  int binCount = 10,
}) {
  assert(binCount > 0);
  final width = 1.0 / binCount;

  final counts = List<int>.filled(binCount, 0);
  final predictedSums = List<double>.filled(binCount, 0);
  final outcomeSums = List<int>.filled(binCount, 0);

  double logLossSum = 0;
  double predictedTotal = 0;
  int outcomeTotal = 0;

  for (final pred in predictions) {
    // Exactly 1.0 belongs in the top bin, not a phantom (binCount)-th bin.
    var idx = (pred.probability / width).floor();
    if (idx >= binCount) idx = binCount - 1;
    if (idx < 0) idx = 0;

    counts[idx]++;
    predictedSums[idx] += pred.probability;
    if (pred.outcome) outcomeSums[idx]++;

    logLossSum += logLossOf(pred.probability, pred.outcome);
    predictedTotal += pred.probability;
    if (pred.outcome) outcomeTotal++;
  }

  final bins = <CalibrationBin>[];
  for (var i = 0; i < binCount; i++) {
    final n = counts[i];
    bins.add(CalibrationBin(
      lowerEdge: i * width,
      upperEdge: (i + 1) * width,
      count: n,
      meanPredicted: n == 0 ? null : predictedSums[i] / n,
      observedRate: n == 0 ? null : outcomeSums[i] / n,
    ));
  }

  final total = predictions.length;
  return CalibrationResult(
    bins: bins,
    total: total,
    logLoss: total == 0 ? null : logLossSum / total,
    meanConfidence: total == 0 ? null : predictedTotal / total,
    overallRate: total == 0 ? null : outcomeTotal / total,
  );
}
