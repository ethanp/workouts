import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/balance/exercise_performance.dart';
import 'package:workouts/balance/lift_suggestion.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/library/templates_provider.dart';
import 'package:workouts/features/library/today_workout_provider.dart';
import 'package:workouts/features/workout_generation/location_equipment.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';

part 'today_state.g.dart';

/// What Today has to offer, apart from any build in flight.
sealed class const TodayState(final TrainingHistory history);

/// A session is under way and can be resumed.
class const TodayInProgress(
  super.history, {
  required final Session session,

  /// Null when its template is gone.
  required final String? name,
}) extends TodayState;

/// A lift shown beside the last time it was done.
sealed class const MainLift({required final String exerciseName}) {
  String get comparison;

  String? get why;
}

/// A lift of a saved workout, which is never edited for the day, so the
/// suggestion stands beside it: "135 lb x 5, three sets. Try 140."
class const SuggestedLift({
  required super.exerciseName,
  required final LiftSuggestion suggestion,
}) extends MainLift {
  @override
  String get comparison => suggestion.label;

  @override
  String get why => suggestion.why;
}

/// A lift of a built session, shown as planned.
class const PlannedLift({
  required super.exerciseName,
  required final LiftSuggestion suggestion,

  /// Weighted working sets of the plan; never empty.
  required final List<PlannedSet> plannedSets,
}) extends MainLift {
  PlannedSet get _heaviest => plannedSets.reduce(
    (held, set) => set.weight!.kilograms > held.weight!.kilograms ? set : held,
  );

  /// "Last time 135 lb x 5, three sets. Today 140." Reps are named only when
  /// they differ from last time's.
  @override
  String get comparison {
    final plannedReps = plannedSets.map((set) => set.reps).nonNulls.toSet();
    final lastReps = suggestion.lastSets
        .map((performed) => performed.reps)
        .nonNulls
        .toSet();
    final reps =
        plannedReps.isEmpty ||
            const SetEquality<int>().equals(plannedReps, lastReps)
        ? ''
        : ' x ${plannedReps.join(', ')}';
    return 'Last time ${suggestion.lastTimeLabel}. '
        'Today ${_heaviest.weight!.inputValue(suggestion.unit)}$reps.';
  }

  /// The suggestion's reason, when the plan follows it. A plan lighter than a
  /// suggestion to go up or stay has none.
  @override
  String? get why {
    final suggested = suggestion.suggestedWeight;
    if (suggested == null) return null;
    final short = suggested.kilograms - _heaviest.weight!.kilograms > 0.25;
    if (short && suggestion.change != LiftChange.lighter) return null;
    return suggestion.why;
  }
}

/// A barbell, kettlebell or club lift of a built session with no logged set.
class const FirstTimeLift({
  required super.exerciseName,
  required final Weight weight,
  required final WeightUnit unit,
}) extends MainLift {
  @override
  String get comparison =>
      'First time. Start with ${weight.spacedLabel(unit)}.';

  @override
  String? get why => null;
}

/// Built for today and not started.
class const TodayReady(
  super.history, {
  required final WorkoutTemplate template,
  required final String request,
  required final String reason,

  /// The exercises of [template] with a weight to show, each once.
  required final List<MainLift> mainLifts,
}) extends TodayState {
  factory withMainLifts(
    TrainingHistory history, {
    required WorkoutTemplate template,
    required String request,
    required String reason,
    required List<TrainingLocation> locations,
  }) {
    final context = WorkoutContext(
      request: SessionRequest(words: request),
      history: history,
      locations: locations,
    );
    final exercisesByName = {
      for (final block in template.blocks)
        for (final exercise in block.exercises) exercise.name: exercise,
    };
    return TodayReady(
      history,
      template: template,
      request: request,
      reason: reason,
      mainLifts: [
        for (final exercise in exercisesByName.values)
          ?_mainLift(context, exercise, isBuilt: template.isFromRequest),
      ],
    );
  }

  static MainLift? _mainLift(
    WorkoutContext context,
    WorkoutExercise exercise, {
    required bool isBuilt,
  }) {
    final planned = exercise.plannedSets
        .where((set) => set.isWorking && (set.weight?.kilograms ?? 0) > 0)
        .toList();
    final suggestion = context.suggestionFor(exercise);
    if (suggestion == null) {
      final implement = LoadedImplement.of(
        exercise.name,
        equipment: exercise.equipment,
        kind: exercise.trainingKind,
      );
      if (!isBuilt || planned.isEmpty || implement == null) return null;
      return FirstTimeLift(
        exerciseName: exercise.name,
        weight: maxBy(
          planned.map((set) => set.weight!),
          (weight) => weight.kilograms,
        )!,
        unit: exercise.weightUnit,
      );
    }
    if (suggestion.lastWeight == null) return null;
    if (!isBuilt) {
      return SuggestedLift(exerciseName: exercise.name, suggestion: suggestion);
    }
    if (planned.isEmpty) return null;
    return PlannedLift(
      exerciseName: exercise.name,
      suggestion: suggestion,
      plannedSets: planned,
    );
  }
}

/// Nothing to start: no request yet, or today's session is done.
class const TodayOpen(super.history, {required final bool finishedToday})
    extends TodayState;

@riverpod
AsyncValue<TodayState> todayState(Ref ref) {
  final activeSession = ref.watch(activeSessionProvider);
  final history = ref.watch(trainingHistoryProvider);
  final reference = ref.watch(todayWorkoutReferenceProvider);
  final templates = ref.watch(workoutTemplatesProvider);
  final locations = ref.watch(locationsProvider);

  final parts = [activeSession, history, reference, templates, locations];
  final failed = parts.firstWhereOrNull(
    (part) => part.hasError && !part.hasValue,
  );
  if (failed != null) {
    return AsyncError(failed.error!, failed.stackTrace ?? StackTrace.current);
  }
  if (parts.any((part) => !part.hasValue)) return const AsyncLoading();

  WorkoutTemplate? templateWithId(String id) =>
      templates.requireValue.firstWhereOrNull((template) => template.id == id);

  final TrainingHistory records = history.requireValue;
  final session = activeSession.requireValue;
  if (session != null) {
    return AsyncData(
      TodayInProgress(
        records,
        session: session,
        name: templateWithId(session.templateId)?.name,
      ),
    );
  }

  final String today = DateTime.now().dayKey;
  final chosen = reference.requireValue;
  if (chosen != null && chosen.isForToday) {
    final template = templateWithId(chosen.templateId);
    final alreadyStarted = records.sessions.any(
      (session) =>
          session.templateId == chosen.templateId &&
          session.startedAt.toLocal().dayKey == today,
    );
    if (template != null && !alreadyStarted) {
      return AsyncData(
        TodayReady.withMainLifts(
          records,
          template: template,
          request: chosen.request,
          reason: chosen.reason,
          locations: locations.requireValue,
        ),
      );
    }
  }

  return AsyncData(
    TodayOpen(
      records,
      finishedToday: records.sessions.any(
        (session) => session.completedAt?.toLocal().dayKey == today,
      ),
    ),
  );
}
