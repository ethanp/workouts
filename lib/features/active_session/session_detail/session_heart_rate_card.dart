import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/features/active_session/session_detail/zone_distribution_section.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/heart_rate_summary.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/widgets/heart_rate_and_speed_chart.dart';

class const SessionHeartRateCard({
  required final Session session,
  required final List<HeartRateSample> samples,
}) extends StatelessWidget {
  List<HeartRateSample> get _countedSamples =>
      samples.whereL((sample) => session.clock.counts(sample.timestamp));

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
              recordedAverageBpm: session.averageHeartRate,
              sessionClock: session.clock,
            ),
          ),
          if (_countedSamples.isNotEmpty) ...[
            ELayout.vSpace.md,
            ZoneDistributionSection(samples: _countedSamples),
          ],
        ],
      ),
    );
  }

  String _avgText() {
    final int? averageBpm =
        session.averageHeartRate ??
        (_countedSamples.isEmpty
            ? null
            : HeartRateSummary(_countedSamples).averageBpm);
    return averageBpm == null ? '--' : '$averageBpm BPM';
  }

  String _maxText() {
    final int? maxBpm =
        session.maxHeartRate ??
        (_countedSamples.isEmpty
            ? null
            : HeartRateSummary(_countedSamples).peak.bpm);
    return maxBpm == null ? '--' : '$maxBpm BPM';
  }
}
