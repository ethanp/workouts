import 'package:workouts/models/uncounted_stretch.dart';

/// Which instants a session's clock counted, and how far into the session each
/// one is. Heart rate recorded at any other instant (paused, cut, or after the
/// session) is not part of the session.
class const SessionClock({
  required final DateTime startedAt,

  /// When the session finished, or its running pause began; null while the
  /// clock is running.
  required final DateTime? stoppedAt,
  required final List<UncountedStretch> uncountedStretches,
}) {
  bool counts(DateTime instant) => timeAt(instant) != null;

  /// The session time at [instant], pauses and cuts left out, or null when the
  /// clock was not counting then. A pause finished before stretches were kept
  /// is unknown, so it is not left out.
  Duration? timeAt(DateTime instant) {
    if (instant.isBefore(startedAt)) return null;
    if (stoppedAt case final DateTime stop when instant.isAfter(stop)) {
      return null;
    }
    Duration sessionTime = instant.difference(startedAt);
    for (final stretch in uncountedStretches) {
      if (!instant.isBefore(stretch.from) && instant.isBefore(stretch.to)) {
        return null;
      }
      sessionTime -= stretch.after(startedAt) - stretch.after(instant);
    }
    return sessionTime;
  }
}
