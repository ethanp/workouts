import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_type.dart';
import 'package:workouts/models/cardio_workout.dart';

extension CardioDaysMissingHeartRate on List<CardioWorkout> {
  /// Days whose cardio points are unknown, wholly or in part.
  Set<DateTime> get daysMissingHeartRate => {
    for (final workout in this)
      if (!workout.hasRecordedHeartRate) workout.startedAt.toLocal().startOfDay,
  };

  /// The cardio points each of [daysMissingHeartRate] probably earned but does
  /// not show: each unrecorded workout's length at the median rate of the
  /// recorded ones of its kind, else of all recorded ones, else one point a
  /// minute (Zone 2).
  Map<DateTime, double> get likelyUnrecordedPointsByDay {
    final recorded = where(
      (workout) =>
          workout.hasRecordedHeartRate && workout.durationSeconds > 0,
    ).toList();
    final Map<CardioType, List<CardioWorkout>> recordedByType = recorded
        .groupListsBy((workout) => workout.activityType);
    final pointsByDay = <DateTime, double>{};
    for (final workout in this) {
      if (workout.hasRecordedHeartRate) continue;
      final comparable = recordedByType[workout.activityType] ?? recorded;
      final double pointsPerMinute = comparable.isEmpty
          ? 1
          : _medianPointsPerMinute(comparable);
      pointsByDay.update(
        workout.startedAt.toLocal().startOfDay,
        (earlierPoints) =>
            earlierPoints + pointsPerMinute * workout.durationSeconds / 60,
        ifAbsent: () => pointsPerMinute * workout.durationSeconds / 60,
      );
    }
    return pointsByDay;
  }

  double _medianPointsPerMinute(List<CardioWorkout> recorded) {
    final rates = [
      for (final workout in recorded)
        workout.zoneTime.weightedCardioSeconds / workout.durationSeconds,
    ]..sort();
    return (rates[(rates.length - 1) ~/ 2] + rates[rates.length ~/ 2]) / 2;
  }
}
