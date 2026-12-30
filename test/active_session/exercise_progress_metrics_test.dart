import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/active_session/session_detail/exercise_progress_metrics.dart';
import 'package:workouts/models/exercise_history_entry.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';

ExerciseProgressMetrics _metrics(Sidedness sidedness) =>
    ExerciseProgressMetrics(
      WorkoutExercise(
        id: 'rocks',
        name: 'Knee-to-wall rocks',
        modality: ExerciseModality.reps,
        prescription: '',
        sidedness: sidedness,
      ),
    );

SessionSetLog _log(int setIndex, int reps, {String block = 'round-1'}) =>
    SessionSetLog(
      id: '$block-$setIndex',
      sessionBlockId: block,
      exerciseId: 'rocks',
      setIndex: setIndex,
      reps: reps,
    );

double _volume(Sidedness sidedness, List<SessionSetLog> logs) =>
    _metrics(sidedness)
        .pointsFromHistory([
          ExerciseHistoryEntry(
            sessionId: 'session',
            completedAt: DateTime(2026, 12, 29),
            templateName: null,
            sets: logs,
          ),
        ])
        .single
        .volume;

void main() {
  test('10 reps on each side is a volume of 10 each side', () {
    expect(_volume(Sidedness.oneSideAtATime, [_log(0, 10), _log(1, 10)]), 10);
    expect(_metrics(Sidedness.oneSideAtATime).volumeLabel, 'Volume each side');
  });

  test('sets in every round add up, one side each', () {
    expect(
      _volume(Sidedness.oneSideAtATime, [
        _log(0, 10),
        _log(1, 10),
        _log(2, 8),
        _log(3, 8),
        _log(0, 6, block: 'round-2'),
        _log(1, 6, block: 'round-2'),
      ]),
      24,
    );
  });

  test('a side logged alone counts in full', () {
    expect(_volume(Sidedness.oneSideAtATime, [_log(0, 60)]), 60);
  });

  test('sets worked together all add up', () {
    expect(_volume(Sidedness.together, [_log(0, 10), _log(1, 10)]), 20);
    expect(_metrics(Sidedness.together).volumeLabel, 'Volume');
  });
}
