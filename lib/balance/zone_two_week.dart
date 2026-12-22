import 'package:collection/collection.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/cardio_workout.dart';

extension RecordedHeartRate on CardioWorkout {
  bool get hasRecordedHeartRate => hasHrSamples || zoneTime.total > 0;
}

/// Zone 2 time in one week (Monday start) against the goal.
class const ZoneTwoWeek({
  required final DateTime weekStart,

  /// Null when the week has cardio but none of it has heart rate. With some
  /// missing, this is what the rest recorded.
  final int? minutes,
  required final int workoutCount,
  required final int workoutsMissingHeartRate,
}) {
  static const goalMinutes = 150;

  factory fromHistory(TrainingHistory history, DateTime weekStart) {
    final workouts = history.cardioWorkouts
        .where(
          (workout) =>
              TrainingHistory.weekStartOf(workout.startedAt) == weekStart,
        )
        .toList();
    final measured = workouts
        .where((workout) => workout.hasRecordedHeartRate)
        .toList();
    return ZoneTwoWeek(
      weekStart: weekStart,
      minutes: workouts.isNotEmpty && measured.isEmpty
          ? null
          : measured.map((workout) => workout.zoneTime.zone2).sum ~/ 60,
      workoutCount: workouts.length,
      workoutsMissingHeartRate: workouts.length - measured.length,
    );
  }

  /// "90 of 150 Zone 2 minutes".
  String get label => minutes == null
      ? 'Zone 2 minutes unknown: no heart rate recorded'
      : '$minutes of $goalMinutes Zone 2 minutes'
            '${workoutsMissingHeartRate == 0 ? '' : ', '
                      '$workoutsMissingHeartRate without heart rate'}';
}
