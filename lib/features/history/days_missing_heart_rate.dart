import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_workout.dart';

extension CardioDaysMissingHeartRate on List<CardioWorkout> {
  /// Days whose cardio points are unknown, wholly or in part.
  Set<DateTime> get daysMissingHeartRate => {
    for (final workout in this)
      if (!workout.hasRecordedHeartRate) workout.startedAt.toLocal().startOfDay,
  };
}
