import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/session_resume/heart_rate_chart_minimized_provider.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/widgets/cardio_metrics_card.dart';

/// Heart rate during a session. Tapping its top line hides or shows the chart;
/// the current, average and maximum bpm stay visible either way.
class const MinimizableHeartRateCard({
  required final List<HeartRateSample> samples,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isMinimized = ref.watch(heartRateChartMinimizedProvider);
    return Material(
      color: EColors.backgroundLift,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        side: const BorderSide(color: EColors.border),
      ),
      child: AnimatedSize(
        duration: EMotion.standard,
        curve: EMotion.curve,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bpmLine(
              isMinimized: isMinimized,
              onActivated: ref
                  .read(heartRateChartMinimizedProvider.notifier)
                  .toggle,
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
      ),
    );
  }

  Widget _bpmLine({
    required bool isMinimized,
    required VoidCallback onActivated,
  }) => Tooltip(
    message: isMinimized
        ? 'Show heart rate chart'
        : 'Minimize heart rate chart',
    child: InkWell(
      onTap: onActivated,
      child: Padding(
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
            Icon(
              isMinimized ? Icons.expand_more : Icons.expand_less,
              size: 20,
              color: EColors.textTertiary,
            ),
          ],
        ),
      ),
    ),
  );
}
