import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/features/active_session/session_detail/zone_distribution_section.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/widgets/heart_rate_and_speed_chart.dart';

class const SessionHeartRateCard({
  required final List<HeartRateSample> samples,
  required final int? averageHeartRate,
  required final int? maxHeartRate,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceLg),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusXl),
        border: Border.all(color: EColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.favorite,
                size: 20,
                color: EColors.textSecondary,
              ),
              ELayout.hSpace.sm,
              Text('Heart rate', style: EText.sectionTitle),
            ],
          ),
          ELayout.vSpace.md,
          Row(
            children: [
              StatPill(label: 'Avg', value: _avgText()),
              ELayout.hSpace.sm,
              StatPill(label: 'Max', value: _maxText()),
            ],
          ),
          ELayout.vSpace.md,
          SizedBox(
            height: 150,
            child: HeartRateAndSpeedChart(
              samples: samples,
              recordedAverageBpm: averageHeartRate,
            ),
          ),
          if (samples.isNotEmpty) ...[
            ELayout.vSpace.md,
            ZoneDistributionSection(samples: samples),
          ],
        ],
      ),
    );
  }

  String _avgText() {
    if (averageHeartRate != null) {
      return '${averageHeartRate!} BPM';
    }
    if (samples.isEmpty) return '--';
    final averageBpm =
        (samples
                    .map((heartRateSample) => heartRateSample.bpm)
                    .reduce((firstBpm, secondBpm) => firstBpm + secondBpm) /
                samples.length)
            .round();
    return '$averageBpm BPM';
  }

  String _maxText() {
    if (maxHeartRate != null) {
      return '${maxHeartRate!} BPM';
    }
    if (samples.isEmpty) return '--';
    final maxBpm = samples
        .map((heartRateSample) => heartRateSample.bpm)
        .reduce(
          (firstBpm, secondBpm) => firstBpm > secondBpm ? firstBpm : secondBpm,
        );
    return '$maxBpm BPM';
  }
}
