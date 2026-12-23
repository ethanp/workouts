import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/stamina_contribution.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/same_type_workout_comparison.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

/// Recent workouts of one type, each as tall as it was long and colored by
/// effort. Easier time stands on the same bar as the rest because it builds
/// stamina too. Tapping or hovering over a workout reads it out in place of the
/// title.
class const StaminaByWorkoutChart({
  required final SameTypeWorkoutComparison comparison,
}) extends StatefulWidget {
  @override
  State<StaminaByWorkoutChart> createState() => _StaminaByWorkoutChartState();
}

class _StaminaByWorkoutChartState() extends State<StaminaByWorkoutChart> {
  static const _barsHeight = 100.0;
  static const _widestBar = 36.0;
  static const _minutesLabelHeight = 18.0;

  /// Narrower than this, "12/21" would run into its neighbor.
  static const _narrowestDatedColumn = 36.0;
  static const _harderColor = HrZonePalette.zone3;
  static const _easierColor = HrZonePalette.zone1;

  late final List<StaminaContribution> _contributions = widget.comparison.peers
      .map(StaminaContribution.new)
      .toList();

  String? _pickedWorkoutId;

  bool _isThisWorkout(CardioWorkout workout) =>
      workout.id == widget.comparison.thisWorkout.id;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _titleOrPickedWorkout(),
      ELayout.vSpace.xs,
      LayoutBuilder(
        builder: (context, constraints) => _workoutBars(
          datesEvery:
              constraints.maxWidth / _contributions.length <
                  _narrowestDatedColumn
              ? 2
              : 1,
        ),
      ),
      ELayout.vSpace.sm,
      _effortLegend(),
    ],
  );

  Widget _effortLegend() => Wrap(
    spacing: ELayout.spaceMd,
    children: [
      _legendEntry(
        HrZonePalette.zone2,
        'Zone 2, about ${HrZone.zone2.lowerBpm} to '
        '${HrZone.zone2.upperBpm} bpm',
      ),
      if (_contributions.any((each) => each.harderSeconds > 0))
        _legendEntry(_harderColor, 'Harder'),
      _legendEntry(_easierColor, 'Easier'),
    ],
  );

  Widget _titleOrPickedWorkout() {
    final picked = _contributions
        .where((each) => each.workout.id == _pickedWorkoutId)
        .firstOrNull;
    final typeName = widget.comparison.thisWorkout.activityType.displayName;
    return Text(
      picked == null
          ? '$typeName minutes, workout by workout'
          : '${picked.workout.startedAt.toLocal().monthDayCaption}: '
                '${picked.caption}',
      style: EText.body.small.copyWith(color: EColors.textPrimary),
    );
  }

  Widget _workoutBars({required int datesEvery}) {
    final longestSeconds = _contributions
        .map((each) => each.workout.durationSeconds)
        .max;
    final heightPerSecond = _barsHeight / math.max(longestSeconds, 1);
    final thisIndex = _contributions.indexWhere(
      (each) => _isThisWorkout(each.workout),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, contribution) in _contributions.indexed)
          Expanded(
            child: _workoutColumn(
              contribution,
              heightPerSecond: heightPerSecond,
              showsDate: (index - thisIndex) % datesEvery == 0,
            ),
          ),
      ],
    );
  }

  Widget _workoutColumn(
    StaminaContribution contribution, {
    required double heightPerSecond,
    required bool showsDate,
  }) {
    final workout = contribution.workout;
    final isThisWorkout = _isThisWorkout(workout);
    final stands = isThisWorkout || workout.id == _pickedWorkoutId;
    final label = EText.body.tiny.inChartFont.copyWith(
      color: stands ? EColors.textPrimary : EColors.textTertiary,
      fontWeight: stands ? FontWeight.w700 : FontWeight.w400,
    );
    final startedAt = workout.startedAt.toLocal();
    return MouseRegion(
      onEnter: (_) => setState(() => _pickedWorkoutId = workout.id),
      onExit: (_) => setState(() => _pickedWorkoutId = null),
      child: GestureDetector(
        key: ValueKey(workout.id),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _pickedWorkoutId = workout.id),
        child: Container(
          decoration: BoxDecoration(
            color: isThisWorkout ? EColors.surfaceRaised : null,
            borderRadius: BorderRadius.circular(ELayout.radiusSm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: _minutesLabelHeight + _barsHeight,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: _minutesLabelHeight,
                      child: Text('${contribution.minutes}', style: label),
                    ),
                    Opacity(
                      opacity: stands ? 1 : 0.6,
                      child: _bar(
                        contribution,
                        heightPerSecond: heightPerSecond,
                      ),
                    ),
                  ],
                ),
              ),
              ELayout.vSpace.xs,
              Visibility.maintain(
                visible: showsDate,
                child: Text(
                  '${startedAt.month}/${startedAt.day}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: label,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// An outline when the effort is unknown.
  Widget _bar(
    StaminaContribution contribution, {
    required double heightPerSecond,
  }) => Container(
    height: contribution.workout.durationSeconds * heightPerSecond,
    constraints: const BoxConstraints(maxWidth: _widestBar),
    margin: const EdgeInsets.symmetric(horizontal: 3),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      border: contribution.isEffortKnown
          ? null
          : Border.all(color: EColors.textMuted),
    ),
    child: contribution.isEffortKnown
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _effort(contribution.easierSeconds, _easierColor),
              _effort(contribution.harderSeconds, _harderColor),
              _effort(contribution.zoneTwoSeconds, HrZonePalette.zone2),
            ],
          )
        : null,
  );

  Widget _effort(int seconds, Color color) => seconds <= 0
      ? const SizedBox.shrink()
      : Expanded(
          flex: seconds,
          child: ColoredBox(color: color),
        );

  Widget _legendEntry(Color color, String text) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      ELayout.hSpace.xs,
      Text(text, style: EText.label.small.inChartFont),
    ],
  );
}
