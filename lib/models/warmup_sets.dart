import 'package:workouts/models/workout_exercise.dart';

/// Domain view over an exercise's planned-set list focused on warmup
/// adjustment. Carries `(plannedSets, exercise, loggedSetCount)` and exposes
/// every rule the UI and repositories need: whether add/remove is currently
/// allowed, and how to produce the next list.
///
/// A set stays fixed once any of its sides is logged. Warmup adjustments can
/// only touch later sets.
class const WarmupSets({
  required final List<PlannedSet> plannedSets,
  required final WorkoutExercise exercise,
  required final int loggedSetCount,
}) {
  int get _firstUnloggedSet =>
      (loggedSetCount + exercise.sidedness.logsPerSet - 1) ~/
      exercise.sidedness.logsPerSet;

  bool get canAdd => _firstUnloggedSet < plannedSets.length;

  /// True when the next unlogged set is itself a warmup. Removing means
  /// dropping that next set; we never delete a logged set.
  bool get canRemove => canAdd && plannedSets[_firstUnloggedSet].isWarmup;

  /// Inserts a warmup before the first wholly unlogged set.
  List<PlannedSet> withOneAdded() {
    final sibling = canRemove ? plannedSets[_firstUnloggedSet] : null;
    final newWarmup = PlannedSet.newWarmup(
      exercise: exercise,
      sibling: sibling,
    );
    return [
      ...plannedSets.sublist(0, _firstUnloggedSet),
      newWarmup,
      ...plannedSets.sublist(_firstUnloggedSet),
    ];
  }

  /// Returns the planned-set list with the next unlogged warmup removed.
  /// Throws when [canRemove] is false; the rule "never delete a logged set"
  /// is enforced once here rather than at every call site.
  List<PlannedSet> withOneRemoved() {
    if (!canRemove) {
      throw StateError(
        'WarmupSets.withOneRemoved called when canRemove is false',
      );
    }
    return [
      ...plannedSets.sublist(0, _firstUnloggedSet),
      ...plannedSets.sublist(_firstUnloggedSet + 1),
    ];
  }
}
