import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_exercise.dart';

class const ExerciseSetPlanContext({
  required final SessionBlock block,
  required final WorkoutExercise exercise,
}) {
  List<SessionSetLog> get exerciseLogs => block.logs.whereL(
    (sessionSetLog) => sessionSetLog.exerciseId == exercise.id,
  );

  int get loggedSetCount => exerciseLogs.length;

  int get plannedSetCount => exercise.effectiveTargetSets;

  bool get isFullyLogged =>
      plannedSetCount > 0 && loggedSetCount >= plannedSetCount;

  PlannedSet? get nextPlannedSet =>
      exercise.plannedSetForLogIndex(loggedSetCount);

  /// 1-based side the next log is for: 2 only when sides are logged apart. Drives the "Side N of 2" caption.
  int get currentSideOfPair =>
      (exerciseLogs.length % exercise.sidedness.logsPerSet) + 1;

  /// The first side's log, when the next log is its second side. That log is
  /// what the second side saves: the two sides of a set never differ.
  SessionSetLog? get firstSideToRepeat =>
      currentSideOfPair == 1 ? null : _mostRecentLog;

  Duration get workDuration => exercise.workDuration ?? Duration.zero;

  /// The countdown into position before a timed set starts itself. Zero for a
  /// set the user just does, whatever setup time the exercise carries.
  Duration get setupDuration =>
      hasTimedWork ? exercise.setupDuration ?? Duration.zero : Duration.zero;

  /// True when sets run on a timer, which auto-starts for the next recommended
  /// exercise. Rest does not count: it only starts once a set is logged.
  bool get hasTimedWork => workDuration > Duration.zero;

  Duration get restDuration => exercise.restDuration ?? Duration.zero;

  /// True when the exercise has any timed phase (setup, work, or rest).
  /// Drives whether the exercise has a timer at all.
  bool get hasTiming => hasTimedWork || restDuration > Duration.zero;

  bool get showsCurrentSetEditor {
    final PlannedSet? plannedSet = nextPlannedSet;
    return exercise.setMetrics.tracksReps ||
        exercise.setMetrics.supportsAddedWeight ||
        exercise.setMetrics.tracksDuration ||
        plannedSet?.reps != null ||
        plannedSet?.weight != null ||
        plannedSet?.duration != null;
  }

  bool get showsTimingWarning {
    return exercise.modality == ExerciseModality.timed &&
        exercise.prescription.contains('setup') &&
        !hasTiming;
  }

  String get setDraftKey => '${exercise.id}:$loggedSetCount';

  WarmupSets get warmupSets => WarmupSets(
    plannedSets: exercise.plannedSets,
    exercise: exercise,
    loggedSetCount: loggedSetCount,
  );

  SessionSetLog? get _mostRecentLog =>
      exerciseLogs.isEmpty ? null : exerciseLogs.last;

  /// When this exercise's last set was done, unless another exercise in the
  /// block came after it: that was not rest.
  DateTime? get restStartedAt {
    final DateTime? lastDoneAt = _mostRecentLog?.loggedAt;
    if (lastDoneAt == null) return null;
    final bool isLatestInBlock = !block.logs.any(
      (log) => log.loggedAt?.isAfter(lastDoneAt) ?? false,
    );
    return isLatestInBlock ? lastDoneAt : null;
  }

  SetLogInput get defaultSetLogInput => SetLogInput.forNextSet(
    exercise: exercise,
    plannedSet: nextPlannedSet,
    priorLog: _mostRecentLog,
  );
}
