import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/stamina_contribution.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/same_type_workout_comparison.dart';
import 'package:workouts/theme/cardio_points_palette.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

/// Recent workouts of one type, each as tall as the cardio points it earned
/// and colored by the heart-rate zones that earned them. Above each bar stand its session
/// minutes, then its cardio points. Tapping or hovering over a workout reads it
/// out in place of the legend.
class const StaminaByWorkoutChart({
  required final SameTypeWorkoutComparison comparison,
}) extends StatefulWidget {
  @override
  State<StaminaByWorkoutChart> createState() => _StaminaByWorkoutChartState();
}

class _StaminaByWorkoutChartState() extends State<StaminaByWorkoutChart> {
  static const _barsHeight = 100.0;
  static const _widestBar = 36.0;
  static const _numberHeight = 16.0;

  /// Keeps the tail of the "p" off the bar.
  static const _gapAboveBar = 3.0;

  /// Narrower than this, "12/21" would run into its neighbor.
  static const _narrowestDatedColumn = 36.0;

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
      _zoneLegendOrPickedWorkout(),
    ],
  );

  Widget _zoneLegend() => Wrap(
    spacing: ELayout.spaceMd,
    children: [
      for (final zone in HrZone.values)
        if (_contributions.any(
          (each) => each.workout.zoneTime.weightedCardioSecondsIn(zone) > 0,
        ))
          _legendEntry(
            HrZonePalette.zoneColors[zone.index],
            HrZonePalette.zoneNames[zone.index],
          ),
    ],
  );

  /// The legend keeps its space while a workout is read out over it, so
  /// nothing below moves.
  Widget _zoneLegendOrPickedWorkout() {
    final picked = _contributions
        .where((each) => each.workout.id == _pickedWorkoutId)
        .firstOrNull;
    return Stack(
      children: [
        Visibility.maintain(visible: picked == null, child: _zoneLegend()),
        if (picked != null)
          Text(
            '${picked.workout.startedAt.toLocal().monthDayCaption}: '
            '${picked.caption}',
            style: EText.label.small.inChartFont.copyWith(
              color: EColors.textPrimary,
            ),
          ),
      ],
    );
  }

  TextStyle get _sessionMinutesStyle =>
      EText.body.tiny.inChartFont.copyWith(color: EColors.textTertiary);

  TextStyle get _cardioPointsStyle => EText.body.tiny.inChartFont.copyWith(
    color: CardioPointsPalette.count,
    fontWeight: FontWeight.w700,
  );

  Widget _workoutBars({required int datesEvery}) {
    final mostCardioSeconds = _contributions
        .map((each) => each.workout.zoneTime.weightedCardioSeconds)
        .max;
    final heightPerCardioSecond = _barsHeight / math.max(mostCardioSeconds, 1);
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
              heightPerCardioSecond: heightPerCardioSecond,
              showsDate: (index - thisIndex) % datesEvery == 0,
            ),
          ),
      ],
    );
  }

  Widget _workoutColumn(
    StaminaContribution contribution, {
    required double heightPerCardioSecond,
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
                height: 2 * _numberHeight + _gapAboveBar + _barsHeight,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    SizedBox(
                      height: _numberHeight,
                      child: Text(
                        '${contribution.minutes}m',
                        style: _sessionMinutesStyle,
                      ),
                    ),
                    SizedBox(
                      height: _numberHeight,
                      child: Text(
                        contribution.isEffortKnown
                            ? '${workout.zoneTime.cardioPoints}p'
                            : '–',
                        style: _cardioPointsStyle,
                      ),
                    ),
                    const SizedBox(height: _gapAboveBar),
                    Opacity(
                      opacity: stands ? 1 : 0.6,
                      child: _bar(
                        contribution,
                        heightPerCardioSecond: heightPerCardioSecond,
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

  /// Nothing when the effort is unknown: a dash stands above instead.
  Widget _bar(
    StaminaContribution contribution, {
    required double heightPerCardioSecond,
  }) => Container(
    constraints: const BoxConstraints(maxWidth: _widestBar),
    margin: const EdgeInsets.symmetric(horizontal: 3),
    clipBehavior: Clip.antiAlias,
    decoration: const BoxDecoration(
      borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final zone in HrZone.values.reversed)
          Container(
            height:
                contribution.workout.zoneTime.weightedCardioSecondsIn(zone) *
                heightPerCardioSecond,
            color: HrZonePalette.zoneColors[zone.index],
          ),
      ],
    ),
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
