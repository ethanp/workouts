import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/features/active_session/block_progress.dart';
import 'package:workouts/features/active_session/current_exercise.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/next_set_drafts.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

/// What the Watch shows about the active session, in words ready to display.
/// The Watch decides nothing itself. [toJson] is decoded by
/// `SessionFromPhone.swift`, so the two change together. Instants are seconds
/// since 1970.
class const SessionOnWatch({
  required final Session session,
  required final BlockProgress Function(SessionBlock block) progressOf,
  required final CurrentExercise? currentExercise,
  required final ActiveTimerRecord? activeTimer,
  required final NextSetDrafts nextSetDrafts,
}) {
  Map<String, Object?> toJson() => {
    'sessionId': session.id,
    'clockStartedAt': _secondsSince1970(session.clockStartedAt),
    'pausedAt': session.isPaused ? _secondsSince1970(session.pausedAt) : null,
    'heartRateZones': [
      for (final zone in HrZone.values)
        {
          'number': zone.index + 1,
          'lowerBpm': zone.lowerBpm,
          'rgb': HrZonePalette.zoneColors[zone.index].toARGB32() & 0xFFFFFF,
        },
    ],
    'blocks': session.blocks.mapL(_block),
    'currentExercise': switch (currentExercise) {
      null => null,
      final current => _currentExercise(current),
    },
    'lastLoggedSet': switch (session.lastLoggedSet) {
      null => null,
      final log => _lastLoggedSet(log),
    },
  };

  /// The one set the Watch can undo. Undo removes an exercise's latest log, so
  /// the index counts its logs, not [SessionSetLog.setIndex].
  Map<String, Object?> _lastLoggedSet(SessionSetLog log) => {
    'blockId': log.sessionBlockId,
    'exerciseId': log.exerciseId,
    'setIndex':
        session.blocks
            .expand((block) => block.logs)
            .where(
              (other) =>
                  other.sessionBlockId == log.sessionBlockId &&
                  other.exerciseId == log.exerciseId,
            )
            .length -
        1,
  };

  Map<String, Object?> _block(SessionBlock block) {
    final BlockProgress progress = progressOf(block);
    return {
      'id': block.id,
      'title': block.type.nameAsCapitalizedWords,
      'round': block.roundLabel,
      'isComplete': progress.allComplete,
      'exercises': [
        for (final exerciseProgress in progress.exerciseProgress)
          {
            'id': exerciseProgress.exercise.id,
            'name': exerciseProgress.exercise.name,
            'loggedSets': exerciseProgress.loggedCount,
            'plannedSets': exerciseProgress.exercise.effectiveTargetSets,
            'isComplete': exerciseProgress.isComplete,
          },
      ],
    };
  }

  Map<String, Object?> _currentExercise(CurrentExercise current) {
    final WorkoutExercise exercise = current.exercise;
    final ExerciseSetPlanContext plan = current.plan;
    return {
      'blockId': current.block.id,
      'exerciseId': exercise.id,
      'name': exercise.name,
      'prescription': exercise.prescriptionLabel,
      'equipment': exercise.equipment,
      'rest': exercise.restDuration?.formattedMinutesOrSeconds,
      'cues': exercise.cues,
      'sets': [
        for (var setIndex = 0; setIndex < plan.plannedSetCount; setIndex++)
          _set(plan, setIndex),
      ],
      'currentSetIndex': plan.loggedSetCount,
      'timer': _timer(current),
    };
  }

  Map<String, Object?> _set(ExerciseSetPlanContext plan, int setIndex) {
    final WorkoutExercise exercise = plan.exercise;
    final PlannedSet? plannedSet = exercise.plannedSetForLogIndex(setIndex);
    final SessionSetLog? log = plan.exerciseLogs.elementAtOrNull(setIndex);
    final int setNumber = setIndex ~/ exercise.sidedness.logsPerSet + 1;
    final int setCount = plan.plannedSetCount ~/ exercise.sidedness.logsPerSet;
    return {
      'position': 'Set $setNumber of $setCount',
      'kind': [
        if (plannedSet?.isWarmup ?? false) 'Warmup',
        if (exercise.sidedness == Sidedness.alternating) 'Alternate sides',
        if (exercise.sidedness == Sidedness.oneSideAtATime)
          'Side ${setIndex % exercise.sidedness.logsPerSet + 1} of ${exercise.sidedness.logsPerSet}',
      ].join(' · '),
      'values': log != null
          ? exercise.setValueLabels(
              reps: log.reps,
              weight: log.weight,
              duration: log.duration,
            )
          : _targetValues(plan, setIndex, plannedSet),
      'intensity': plannedSet?.targetIntensity,
      'isLogged': log != null,
    };
  }

  /// The next set shows what the phone's set editor holds; later sets show the
  /// plan.
  List<String> _targetValues(
    ExerciseSetPlanContext plan,
    int setIndex,
    PlannedSet? plannedSet,
  ) {
    final bool isNext = setIndex == plan.loggedSetCount;
    final bool hasTarget =
        plannedSet != null ||
        plan.exerciseLogs.isNotEmpty ||
        nextSetDrafts.draftFor(plan) != null;
    if (isNext && hasTarget) {
      final SetLogInput target = nextSetDrafts.nextSetInput(plan);
      return plan.exercise.setValueLabels(
        reps: target.reps,
        weight: target.weight,
        duration: target.duration,
      );
    }
    return plan.exercise.setValueLabels(
      reps: plannedSet?.reps,
      weight: plannedSet?.weight,
      duration: plannedSet?.duration,
    );
  }

  Map<String, Object?>? _timer(CurrentExercise current) {
    final ActiveTimerRecord? timer = activeTimer;
    if (timer == null) return null;
    final isForCurrentExercise = TimerIdentity(
      sessionId: session.id,
      blockId: current.block.id,
      exerciseId: current.exercise.id,
    ).matches(timer);
    if (!isForCurrentExercise) return null;
    return {
      'phase': timer.phase.name,
      'endsAt': _secondsSince1970(timer.endsAt),
      'pausedRemaining': timer.pausedRemaining?.inSeconds,
    };
  }

  static double? _secondsSince1970(DateTime? instant) =>
      instant == null ? null : instant.millisecondsSinceEpoch / 1000;
}
