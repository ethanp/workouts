import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

const _warmup = PlannedSet(
  type: PlannedSetType.warmup,
  reps: 8,
  weight: Weight.kilograms(20),
);
const _working = PlannedSet(
  reps: 5,
  weight: Weight.kilograms(60),
  targetIntensity: 'RIR 2',
);

WorkoutExercise _exercise({
  String name = 'Back Squat',
  List<PlannedSet> plannedSets = const [],
  Sidedness sidedness = Sidedness.together,
}) => WorkoutExercise(
  id: 'exercise',
  name: name,
  modality: ExerciseModality.reps,
  prescription: 'legacy',
  plannedSets: plannedSets,
  sidedness: sidedness,
);

WarmupSets _warmups(
  List<PlannedSet> plannedSets, {
  required int logged,
  Sidedness sidedness = Sidedness.together,
}) => WarmupSets(
  plannedSets: plannedSets,
  exercise: _exercise(plannedSets: plannedSets, sidedness: sidedness),
  loggedSetCount: logged,
);

void main() {
  group('stored planned sets', () {
    const plannedSets = [
      _warmup,
      _working,
      PlannedSet(duration: Duration(seconds: 30), unitRemaining: 2),
    ];

    test('come back as saved, also when synced rows encoded them twice', () {
      final stored = PlannedSet.listToJsonString(plannedSets);
      expect(PlannedSet.listFromJsonString(stored), plannedSets);
      expect(PlannedSet.listFromJsonString(jsonEncode(stored)), plannedSets);
    });

    test('keep the weight under weightKg, which every build reads', () {
      expect(_working.toJson()['weightKg'], 60);
    });

    test('throw when malformed instead of inventing sets', () {
      for (final malformed in ['{not json', '"not a list"', '["not a map"]']) {
        expect(
          () => PlannedSet.listFromJsonString(malformed),
          throwsFormatException,
          reason: malformed,
        );
      }
    });
  });

  test('the prescription sums up the sets', () {
    String label(String name, List<PlannedSet> plannedSets) =>
        _exercise(name: name, plannedSets: plannedSets).prescriptionLabel;
    PlannedSet swing(String? intensity) => PlannedSet(
      reps: 10,
      weight: const Weight.kilograms(20),
      targetIntensity: intensity,
    );

    expect(
      label('Back Squat', const [_warmup, _warmup, _working, _working]),
      '2 warmup + 2 x 5 @ 132lb, RIR 2',
    );
    expect(
      label('Kettlebell Swing', [swing(null), swing(null)]),
      '2 x 10 @ 20kg',
    );
    expect(
      label('Kettlebell Swing', [swing('RIR 3'), swing('RIR 1')]),
      '2 working',
    );
  });

  test('a typed weight is read in the unit the exercise shows', () {
    final machine = _exercise(name: 'Chest Press Machine');
    final kettlebell = _exercise(name: 'Kettlebell Swing');

    final fiftyPounds = Weight.fromInput('50', machine.weightUnit)!;
    expect(fiftyPounds.kilograms, closeTo(22.68, 0.01));
    expect(fiftyPounds.formatFor(machine), '50lb');
    final twentyKilograms = Weight.fromInput('20', kettlebell.weightUnit)!;
    expect(twentyKilograms, const Weight.kilograms(20));
    expect(twentyKilograms.formatFor(kettlebell), '20kg');
  });

  group('changing warm-ups mid-exercise', () {
    test('never touches a logged set', () {
      final oneLogged = _warmups(const [_warmup, _warmup, _working], logged: 1);
      expect(oneLogged.withOneRemoved(), const [_warmup, _working]);

      final warmupsLogged = _warmups(const [_warmup, _working], logged: 1);
      expect(warmupsLogged.canRemove, isFalse);
      expect(warmupsLogged.withOneRemoved, throwsStateError);

      expect(_warmups(const [_working], logged: 1).canAdd, isFalse);
    });

    test('counts a set as logged from its first side', () {
      final oneSideLogged = _warmups(
        const [_warmup, _working],
        logged: 1,
        sidedness: Sidedness.oneSideAtATime,
      );
      expect(oneSideLogged.canRemove, isFalse);
      expect(oneSideLogged.withOneAdded().first, _warmup);
      expect(oneSideLogged.withOneAdded()[1].isWarmup, isTrue);
    });

    test('repeats the next warm-up, or the working reps without weight', () {
      expect(_warmups(const [_warmup, _working], logged: 0).withOneAdded(), [
        _warmup,
        _warmup,
        _working,
      ]);
      expect(_warmups(const [_working], logged: 0).withOneAdded(), const [
        PlannedSet(type: PlannedSetType.warmup, reps: 5),
        _working,
      ]);
    });

    test('times the warm-up of an exercise that is held', () {
      const plank = WorkoutExercise(
        id: 'plank',
        name: 'Plank',
        modality: ExerciseModality.hold,
        prescription: '',
        setMetricsStyle: ExerciseSetMetricsStyle.durationOnly,
        workDuration: Duration(seconds: 45),
      );
      final warmup = PlannedSet.newWarmup(exercise: plank);
      expect(warmup.reps, isNull);
      expect(warmup.duration, const Duration(seconds: 45));
    });
  });
}
