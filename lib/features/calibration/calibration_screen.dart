import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/calibration.dart';
import '../../providers/providers.dart';

class CalibrationScreen extends ConsumerWidget {
  const CalibrationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(calibrationProvider);
    final binCount = ref.watch(binCountProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Calibration')),
      body: result == null
          ? const Center(child: CircularProgressIndicator())
          : result.total == 0
              ? const _NoData()
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'Reliability diagram',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Each point is a probability bucket: where you land vs. '
                      'the dashed line shows over- or under-confidence. Bigger '
                      'dots hold more predictions.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    AspectRatio(
                      aspectRatio: 1,
                      child: _ReliabilityChart(result: result),
                    ),
                    const SizedBox(height: 24),
                    _StatsGrid(result: result),
                    const SizedBox(height: 24),
                    Text('Buckets',
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 5, label: Text('5')),
                        ButtonSegment(value: 10, label: Text('10')),
                        ButtonSegment(value: 20, label: Text('20')),
                      ],
                      selected: {binCount},
                      onSelectionChanged: (s) =>
                          ref.read(binCountProvider.notifier).setCount(s.first),
                    ),
                  ],
                ),
    );
  }
}

class _ReliabilityChart extends StatelessWidget {
  const _ReliabilityChart({required this.result});

  final CalibrationResult result;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final points = result.bins
        .where((b) => b.count > 0)
        .map((b) => (
              spot: FlSpot(b.meanPredicted!, b.observedRate!),
              count: b.count,
            ))
        .toList();

    final maxCount =
        points.isEmpty ? 1 : points.map((p) => p.count).reduce((a, b) => a > b ? a : b);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: 1,
        minY: 0,
        maxY: 1,
        gridData: FlGridData(
          show: true,
          horizontalInterval: 0.25,
          verticalInterval: 0.25,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
          getDrawingVerticalLine: (_) =>
              FlLine(color: scheme.outlineVariant, strokeWidth: 0.5),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: scheme.outlineVariant),
        ),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            axisNameWidget: const Text('Predicted probability'),
            sideTitles: SideTitles(
              showTitles: true,
              interval: 0.5,
              reservedSize: 28,
              getTitlesWidget: (v, _) => Text('${(v * 100).round()}%',
                  style: const TextStyle(fontSize: 10)),
            ),
          ),
          leftTitles: AxisTitles(
            axisNameWidget: const Text('Observed rate'),
            sideTitles: SideTitles(
              showTitles: true,
              interval: 0.5,
              reservedSize: 36,
              getTitlesWidget: (v, _) => Text('${(v * 100).round()}%',
                  style: const TextStyle(fontSize: 10)),
            ),
          ),
        ),
        lineBarsData: [
          // Perfect-calibration reference diagonal.
          LineChartBarData(
            spots: const [FlSpot(0, 0), FlSpot(1, 1)],
            isCurved: false,
            color: scheme.outline,
            barWidth: 1.5,
            dashArray: [6, 4],
            dotData: const FlDotData(show: false),
          ),
          // Actual calibration curve.
          LineChartBarData(
            spots: points.map((p) => p.spot).toList(),
            isCurved: false,
            color: scheme.primary,
            barWidth: 2,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, xPct, bar, index) {
                final count = points[index].count;
                final radius = 3.0 + 6.0 * (count / maxCount);
                return FlDotCirclePainter(
                  radius: radius,
                  color: scheme.primary,
                  strokeWidth: 1.5,
                  strokeColor: scheme.surface,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.result});

  final CalibrationResult result;

  @override
  Widget build(BuildContext context) {
    String pct(double? v) => v == null ? '—' : '${(v * 100).round()}%';

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.4,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: [
        _StatTile(
          label: 'Log loss',
          value: result.logLoss == null
              ? '—'
              : result.logLoss!.toStringAsFixed(3),
          hint: 'lower is better',
        ),
        _StatTile(label: 'Resolved', value: '${result.total}'),
        _StatTile(label: 'Mean confidence', value: pct(result.meanConfidence)),
        _StatTile(label: 'Actual completion', value: pct(result.overallRate)),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, this.hint});

  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          if (hint != null)
            Text(hint!, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.insights,
                size: 64, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text('No resolved predictions yet',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Resolve some tasks (completed or not) and your calibration '
              'curve will build up here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
