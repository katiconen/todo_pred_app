import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:todo_pred_app/domain/calibration.dart';

void main() {
  group('logLossOf', () {
    test('rewards a confident correct prediction', () {
      expect(logLossOf(0.9, true), closeTo(-math.log(0.9), 1e-9));
    });

    test('clamps 100% wrong to a large finite penalty (not infinity)', () {
      final loss = logLossOf(1.0, false);
      expect(loss.isFinite, isTrue);
      expect(loss, closeTo(-math.log(kLogLossEpsilon), 1e-9));
    });

    test('clamps 0% wrong to a large finite penalty (not infinity)', () {
      final loss = logLossOf(0.0, true);
      expect(loss.isFinite, isTrue);
      expect(loss, closeTo(-math.log(kLogLossEpsilon), 1e-9));
    });
  });

  group('computeCalibration', () {
    test('empty input yields nulls, not a crash', () {
      final r = computeCalibration([]);
      expect(r.total, 0);
      expect(r.logLoss, isNull);
      expect(r.meanConfidence, isNull);
      expect(r.overallRate, isNull);
      expect(r.bins.length, 10);
    });

    test('mean log loss matches the manual average', () {
      final preds = [
        const ResolvedPrediction(probability: 0.5, outcome: true),
        const ResolvedPrediction(probability: 0.5, outcome: false),
      ];
      final r = computeCalibration(preds);
      // Both contribute -ln(0.5); the average is also -ln(0.5).
      expect(r.logLoss, closeTo(-math.log(0.5), 1e-9));
      expect(r.meanConfidence, closeTo(0.5, 1e-9));
      expect(r.overallRate, closeTo(0.5, 1e-9));
    });

    test('probability of exactly 1.0 lands in the top bin', () {
      final r = computeCalibration(
        [const ResolvedPrediction(probability: 1.0, outcome: true)],
        binCount: 10,
      );
      expect(r.bins.last.count, 1);
      expect(r.bins.last.observedRate, 1.0);
      // No other bin captured it.
      expect(r.bins.take(9).every((b) => b.count == 0), isTrue);
    });

    test('a well-calibrated bin sits on the diagonal', () {
      // 10 predictions at 30%: exactly 3 succeed -> observed rate 0.3.
      final preds = [
        for (var i = 0; i < 10; i++)
          ResolvedPrediction(probability: 0.3, outcome: i < 3),
      ];
      final r = computeCalibration(preds, binCount: 10);
      final bin = r.bins.firstWhere((b) => b.count > 0);
      expect(bin.meanPredicted, closeTo(0.3, 1e-9));
      expect(bin.observedRate, closeTo(0.3, 1e-9));
    });

    test('respects a custom bin count', () {
      final r = computeCalibration(
        [const ResolvedPrediction(probability: 0.42, outcome: true)],
        binCount: 5,
      );
      expect(r.bins.length, 5);
      // 0.42 falls in the third bucket (0.4..0.6).
      expect(r.bins[2].count, 1);
    });
  });
}
