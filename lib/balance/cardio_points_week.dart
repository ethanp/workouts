import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';

extension RecordedHeartRate on CardioWorkout {
  bool get hasRecordedHeartRate => hasHrSamples || zoneTime.total > 0;
}

/// Cardio points in 7 days in a row against the goal: all cardio, weighed by
/// heart rate ([HrZoneTime.weightedCardioSeconds]).
class const CardioPointsWeek({
  /// The first of the 7 days.
  required final DateTime weekStart,

  /// Null when the week has cardio but none of it has heart rate. With some
  /// missing, this is what the rest recorded.
  final int? points,
  required final int workoutCount,
  required final int workoutsMissingHeartRate,
}) {
  static const goalPoints = 150;

  /// The 7 days ending with the day of [moment], that day included.
  factory endingOn(TrainingHistory history, DateTime moment) =>
      CardioPointsWeek.fromHistory(
        history,
        moment.startOfDay.shiftedByDays(-6),
      );

  factory fromHistory(TrainingHistory history, DateTime weekStart) {
    final end = weekStart.shiftedByDays(7);
    final workouts = history.cardioWorkouts
        .where(
          (workout) =>
              !workout.startedAt.isBefore(weekStart) &&
              workout.startedAt.isBefore(end),
        )
        .toList();
    final measured = workouts
        .where((workout) => workout.hasRecordedHeartRate)
        .toList();
    return CardioPointsWeek(
      weekStart: weekStart,
      points: workouts.isNotEmpty && measured.isEmpty
          ? null
          : (measured
                        .map(
                          (workout) => workout.zoneTime.weightedCardioSeconds,
                        )
                        .sum /
                    60)
                .round(),
      workoutCount: workouts.length,
      workoutsMissingHeartRate: workouts.length - measured.length,
    );
  }

  /// "90 of 150 cardio points".
  String get label => points == null
      ? 'Cardio points unknown: no heart rate recorded'
      : '$points of $goalPoints cardio points'
            '${workoutsMissingHeartRate == 0 ? '' : ', '
                      '$workoutsMissingHeartRate without heart rate'}';
}
