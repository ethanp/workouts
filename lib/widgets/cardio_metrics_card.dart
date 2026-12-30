import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/heart_rate_summary.dart';
import 'package:workouts/models/cardio_route_point.dart';
import 'package:workouts/models/session_clock.dart';
import 'package:workouts/models/speed_sample.dart';

import 'heart_rate_and_speed_chart.dart';

class const CardioMetricsCard({
  required final List<HeartRateSample> samples,
  final List<CardioRoutePoint> routePoints = const [],
  final double? recordedAverageBpm,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speedSamples = SpeedSample.fromRoutePoints(routePoints);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            speedSamples.isEmpty ? 'Heart rate' : 'Heart rate and speed',
            style: EText.sectionTitle,
          ),
          ELayout.vSpace.xs,
          CardioMetricsHeader(
            samples: samples,
            speedSamples: speedSamples,
            recordedAverageBpm: recordedAverageBpm,
          ),
          ELayout.vSpace.sm,
          CardioMetricsTimeline(
            samples: samples,
            speedSamples: speedSamples,
            recordedAverageBpm: recordedAverageBpm,
          ),
        ],
      ),
    );
  }
}

class const CardioMetricsHeader({
  required final List<HeartRateSample> samples,
  required final List<SpeedSample> speedSamples,
  final double? recordedAverageBpm,

  /// The reading right now, shown ahead of the average and maximum.
  final int? latestBpm,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ELayout.spaceMd,
      runSpacing: ELayout.spaceXs,
      children: [
        samples.isEmpty && latestBpm == null
            ? _waitingState()
            : _heartRateSection(),
        if (speedSamples.isNotEmpty) _speedSection(),
      ],
    );
  }

  Widget _heartRateSection() {
    if (samples.isEmpty) {
      return _legendEntry(CardioChartSeries.heartRate, '$latestBpm bpm');
    }
    final summary = HeartRateSummary(
      samples,
      recordedAverageBpm: recordedAverageBpm,
    );
    final averageAndMax = 'Avg ${summary.averageBpm} · Max ${summary.peak.bpm}';
    return _legendEntry(
      CardioChartSeries.heartRate,
      latestBpm != null
          ? '$latestBpm bpm · $averageAndMax'
          : '$averageAndMax bpm',
    );
  }

  Widget _waitingState() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.favorite_border, color: EColors.textTertiary, size: 20),
      ELayout.hSpace.xs,
      Text(
        'No heart rate data',
        style: EText.caption.copyWith(color: EColors.textTertiary),
      ),
    ],
  );

  Widget _speedSection() {
    final speeds = speedSamples.mapL(
      (cardioSpeedSample) => cardioSpeedSample.speedKmh,
    );
    final avgKmh = speeds.reduce((a, b) => a + b) / speeds.length;
    final maxKmh = speeds.reduce((a, b) => a > b ? a : b);

    return _legendEntry(
      CardioChartSeries.speed,
      'Avg ${_mphCaption(avgKmh)} · Max ${_mphCaption(maxKmh)}',
    );
  }

  Widget _legendEntry(CardioChartSeries series, String words) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CardioChartLegendDot(color: series.color),
      ELayout.hSpace.xs,
      Flexible(
        child: Text(
          words,
          style: EText.caption.inChartFont.copyWith(
            color: EColors.textTertiary,
          ),
        ),
      ),
    ],
  );

  String _mphCaption(double speedKmh) =>
      '${(speedKmh * 0.621371).toStringAsFixed(1)} mph';
}

class const CardioChartLegendDot({required final Color color})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class const CardioMetricsTimeline({
  required final List<HeartRateSample> samples,
  required final List<SpeedSample> speedSamples,
  final double? recordedAverageBpm,
  final SessionClock? sessionClock,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: HeartRateAndSpeedChart(
        samples: samples,
        speedSamples: speedSamples,
        recordedAverageBpm: recordedAverageBpm,
        sessionClock: sessionClock,
      ),
    );
  }
}
