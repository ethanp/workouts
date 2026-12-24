import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/session_indicators.dart';
import 'package:workouts/features/active_session/session_resume/heart_rate_chart_minimized_provider.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/widgets/cardio_metrics_card.dart';

/// Heart rate during a session. Tapping its top line hides or shows the chart;
/// the current, average and maximum bpm stay visible either way.
class const MinimizableHeartRateCard({
  required final List<HeartRateSample> samples,

  /// Null on a device with no paired Watch.
  required final bool? watchConnected,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: EColors.backgroundLift,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ELayout.radiusMd),
      side: const BorderSide(color: EColors.border),
    ),
    // Nothing to minimize until there is a reading to chart.
    child: samples.isEmpty ? _bpmLine() : _minimizableChart(ref),
  );

  Widget _minimizableChart(WidgetRef ref) {
    final bool isMinimized = ref.watch(heartRateChartMinimizedProvider);
    return AnimatedSize(
      duration: EMotion.standard,
      curve: EMotion.curve,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tooltip(
            message: isMinimized
                ? 'Show heart rate chart'
                : 'Minimize heart rate chart',
            child: InkWell(
              onTap: ref.read(heartRateChartMinimizedProvider.notifier).toggle,
              child: _bpmLine(
                trailing: Icon(
                  isMinimized ? Icons.expand_more : Icons.expand_less,
                  size: 20,
                  color: EColors.textTertiary,
                ),
              ),
            ),
          ),
          if (!isMinimized)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                ELayout.spaceMd,
                ELayout.spaceXs,
                ELayout.spaceMd,
                ELayout.spaceMd,
              ),
              child: CardioMetricsTimeline(
                samples: samples,
                speedSamples: const [],
              ),
            ),
        ],
      ),
    );
  }

  Widget _bpmLine({Widget? trailing}) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: ELayout.spaceMd,
      vertical: ELayout.spaceSm,
    ),
    child: Row(
      children: [
        Expanded(
          child: CardioMetricsHeader(
            samples: samples,
            speedSamples: const [],
            showLatest: true,
          ),
        ),
        // Live readings already say the Watch is connected.
        if (watchConnected case final bool isConnected
            when !isConnected || samples.isEmpty) ...[
          WatchConnectionIndicator(isConnected: isConnected),
          ELayout.hSpace.sm,
        ],
        ?trailing,
      ],
    ),
  );
}
