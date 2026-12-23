import 'dart:math' as math;

import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/models/hr_zone_time.dart';

/// What one cardio workout did for stamina: its minutes, and at what effort.
///
/// No effort is called better than another. In trials, low-intensity training improved
/// fitness, more of it with more effort, and most outcomes had no minimum
/// effort (Nuuttila et al. 2026, doi 10.1111/sms.70208). The zone limits are fixed estimates that differ between people (Meixner et al. 2025,
/// doi 10.1155/tsm2/2008291), so words built on them say "about".
class StaminaContribution(final CardioWorkout workout) {
  static const _mostly = 0.75;

  /// False when no heart rate was recorded, so the effort is unknown.
  bool get isEffortKnown => workout.hasRecordedHeartRate;

  int get zoneTwoSeconds => workout.zoneTime.zone2;

  int get harderSeconds => workout.zoneTime.gteZone2 - zoneTwoSeconds;

  /// Never negative: recorded zones can run a few seconds past the duration.
  int get easierSeconds =>
      math.max(0, workout.durationSeconds - workout.zoneTime.gteZone2);

  int get minutes => workout.duration.inMinutes;

  /// "10 minutes of cardio".
  String get headline =>
      '$minutes ${minutes == 1 ? 'minute' : 'minutes'} of cardio';

  /// What the effort means for stamina.
  String get explanation {
    if (!isEffortKnown) {
      return 'No heart rate was recorded, so the effort is unknown.';
    }
    if (zoneTwoSeconds >= workout.durationSeconds * _mostly) {
      return 'Mostly at about ${HrZone.zone2.lowerBpm} to '
          '${HrZone.zone2.upperBpm} bpm, an easy effort that builds stamina.';
    }
    if (harderSeconds > easierSeconds) {
      return 'Much of it was a harder effort. That builds stamina too.';
    }
    return 'A gentle effort. It keeps you moving, and it builds stamina too.';
  }

  /// "10 min, 11 Zone 2 minutes · 135 bpm": harder minutes count for more.
  String get caption {
    if (!isEffortKnown) return '$minutes min · no heart rate';
    final averageBpm = workout.averageHeartRateBpm;
    return '$minutes min, ${workout.zoneTime.zoneTwoEquivalentMinutes} '
        'Zone 2 minutes'
        '${averageBpm == null ? '' : ' · ${averageBpm.round()} bpm'}';
  }
}
