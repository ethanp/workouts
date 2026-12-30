import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/timestamped_heart_rate.dart';

class const ZoneDistributionSection({
  required final List<HeartRateSample> samples,
}) extends StatefulWidget {
  @override
  State<ZoneDistributionSection> createState() =>
      ZoneDistributionSectionState();
}

class ZoneDistributionSectionState() extends State<ZoneDistributionSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => setState(() => _expanded = !_expanded),
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              Text(
                'Zone Distribution',
                style: EText.caption.copyWith(
                  color: EColors.textTertiary,
                  fontWeight: EText.emphasisWeight,
                ),
              ),
              ELayout.hSpace.xs,
              Icon(
                _expanded ? Icons.expand_less : Icons.expand_more,
                size: 11,
                color: EColors.textMuted,
              ),
            ],
          ),
        ),
        if (_expanded) ...[
          ELayout.vSpace.sm,
          ZoneBreakdown(samples: widget.samples),
        ],
      ],
    );
  }
}

class const ZoneBreakdown({required final List<HeartRateSample> samples})
    extends StatelessWidget {
  static const _easyColor = Color(0xFF3FB37F);
  static const _steadyColor = Color(0xFFF0B347);
  static const _hardColor = Color(0xFFE15A64);

  @override
  Widget build(BuildContext context) {
    final zoneTime = _zoneTime();
    if (zoneTime.total == 0) {
      return Text(
        'Not enough heart rate recorded to show effort.',
        style: EText.caption.copyWith(color: EColors.textMuted),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                if (zoneTime.easyAerobicSeconds > 0)
                  Flexible(
                    flex: zoneTime.easyAerobicSeconds,
                    child: Container(color: _easyColor),
                  ),
                if (zoneTime.zone3 > 0)
                  Flexible(
                    flex: zoneTime.zone3,
                    child: Container(color: _steadyColor),
                  ),
                if (zoneTime.hardAerobicSeconds > 0)
                  Flexible(
                    flex: zoneTime.hardAerobicSeconds,
                    child: Container(color: _hardColor),
                  ),
              ],
            ),
          ),
        ),
        ELayout.vSpace.xs,
        Row(
          children: [
            _pill('${zoneTime.easyAerobicSeconds ~/ 60}m easy', _easyColor),
            ELayout.hSpace.xs,
            _pill('${zoneTime.zone3Minutes}m steady', _steadyColor),
            ELayout.hSpace.xs,
            _pill('${zoneTime.hardAerobicSeconds ~/ 60}m hard', _hardColor),
          ],
        ),
      ],
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Text(
        label,
        style: EText.label.small.inChartFont.copyWith(color: color),
      ),
    );
  }

  HrZoneTime _zoneTime() {
    final timestamped =
        samples.map((sample) => sample.asTimestampedHeartRate).toList()..sort(
          (firstSample, secondSample) =>
              firstSample.timestamp.compareTo(secondSample.timestamp),
        );

    return HrZoneTime.fromSamples(timestamped);
  }
}

class const StatPill({required final String label, required final String value})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceSm,
        vertical: ELayout.spaceXs,
      ),
      decoration: BoxDecoration(
        color: EColors.surface,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
        border: Border.all(color: EColors.border),
      ),
      child: Row(
        children: [
          Text(
            '$label ',
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
          Text(value, style: EText.caption),
        ],
      ),
    );
  }
}
