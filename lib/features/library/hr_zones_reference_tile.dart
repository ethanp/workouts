import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/theme/hr_zone_palette.dart';
import 'package:workouts/models/hr_zone_time.dart';

/// Read-only reference table of the fixed 5 zones: their bpm boundaries, and
/// what a minute at each midpoint is worth in Zone 2 minutes.
class const HrZonesReferenceTile() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          ELayout.vSpace.md,
          _zoneTable(context),
          ELayout.vSpace.sm,
          Text(
            'Zone 2 minutes count every cardio minute by its exact heart '
            'rate: these amounts at the middle of each zone, and a straight '
            'line in between.',
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _header() => Row(
    children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: EColors.surface,
          borderRadius: BorderRadius.circular(ELayout.radiusSm),
        ),
        child: const Icon(Icons.favorite, color: EColors.danger, size: 18),
      ),
      ELayout.hSpace.md,
      Text('Heart rate zones', style: EText.sectionTitle),
    ],
  );

  Widget _zoneTable(BuildContext context) {
    final zoneCodeStyle = EText.caption.copyWith(fontWeight: FontWeight.w600);
    final weightWidth = HrZone.values
        .map((zone) => zone.effortWeightLabel)
        .toList()
        .widestLaidOutWidthIn(context, EText.caption);
    final zoneCodeWidth = [
      for (var zoneIndex = 0; zoneIndex < 5; zoneIndex++) 'Z${zoneIndex + 1}',
    ].widestLaidOutWidthIn(context, zoneCodeStyle);

    return Column(
      children: [
        for (var zoneIndex = 0; zoneIndex < 5; zoneIndex++)
          _zoneRow(
            zoneIndex: zoneIndex,
            zoneCodeWidth: zoneCodeWidth,
            zoneCodeStyle: zoneCodeStyle,
            weightWidth: weightWidth,
          ),
      ],
    );
  }

  Widget _zoneRow({
    required int zoneIndex,
    required double zoneCodeWidth,
    required TextStyle zoneCodeStyle,
    required double weightWidth,
  }) {
    final lowerBpm = HrZone.values[zoneIndex].lowerBpm;
    final upperBpm = HrZone.values[zoneIndex].upperBpm;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          _zoneSwatch(zoneIndex),
          ELayout.hSpace.sm,
          SizedBox(
            width: zoneCodeWidth,
            child: Text(
              'Z${zoneIndex + 1}',
              style: zoneCodeStyle.copyWith(
                color: HrZonePalette.zoneColors[zoneIndex],
              ),
              maxLines: 1,
              softWrap: false,
            ),
          ),
          ELayout.hSpace.sm,
          Expanded(
            child: Text(
              HrZonePalette.zoneShortNames[zoneIndex],
              style: EText.caption.copyWith(color: EColors.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ELayout.hSpace.md,
          Text(
            '$lowerBpm–$upperBpm bpm',
            style: EText.caption.copyWith(color: EColors.textTertiary),
            maxLines: 1,
            softWrap: false,
          ),
          ELayout.hSpace.md,
          SizedBox(
            width: weightWidth,
            child: Text(
              HrZone.values[zoneIndex].effortWeightLabel,
              textAlign: TextAlign.right,
              style: EText.caption,
              maxLines: 1,
              softWrap: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _zoneSwatch(int zoneIndex) => Container(
    width: 8,
    height: 8,
    decoration: BoxDecoration(
      color: HrZonePalette.zoneColors[zoneIndex],
      shape: BoxShape.circle,
    ),
  );
}
