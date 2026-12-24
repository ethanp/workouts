import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_workout.dart';

/// What one cardio workout did for stamina: its minutes, and at what effort.
///
/// No effort is called better than another. In trials, low-intensity training
/// improved fitness, more of it with more effort, and most outcomes had no
/// minimum effort (Nuuttila et al. 2026, doi 10.1111/sms.70208).
class StaminaContribution(final CardioWorkout workout) {
  /// False when no heart rate was recorded, so the effort is unknown.
  bool get isEffortKnown => workout.hasRecordedHeartRate;

  int get minutes => workout.duration.inMinutes;

  /// "10 min, 11 cardio points · 135 bpm": harder minutes earn more.
  String get caption {
    if (!isEffortKnown) return '$minutes min · no heart rate';
    final averageBpm = workout.averageHeartRateBpm;
    return '$minutes min, ${workout.zoneTime.cardioPoints} '
        'cardio points'
        '${averageBpm == null ? '' : ' · ${averageBpm.round()} bpm'}';
  }
}
