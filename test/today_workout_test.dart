import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/today_workout.dart';
import 'package:workouts/models/workout_exercise.dart';

const _date = '2026-12-19';
final _draft = jsonEncode({
  'version': 1,
  'date': _date,
  'id': '2ee970e6-223a-4d17-ae99-f986e572c71c',
  'workout': {
    'name': 'Full-body mobility',
    'blocks': [
      {
        'title': 'Warm-up',
        'type': 'warmup',
        'targetSeconds': 300,
        'exercises': [
          {'name': 'Easy march', 'durationSeconds': 180},
          {'name': 'Brisk march', 'durationSeconds': 120},
        ],
      },
      {
        'title': 'Mobility',
        'type': 'mobility',
        'targetSeconds': 300,
        'exercises': [
          {
            'name': 'Open book',
            'reps': 6,
            'sets': 2,
            'eachSide': true,
            'cues': ['Keep the knees stacked.'],
          },
        ],
      },
    ],
  },
});

void main() {
  test('today’s draft preserves order, timed intervals, and per-side sets', () {
    final template = TodayWorkout.decode(_draft, localDate: _date)!;
    final warmup = template.blocks.first;
    expect(warmup.exercises.map((exercise) => exercise.name), [
      'Easy march',
      'Brisk march',
    ]);
    expect(warmup.targetDuration, const Duration(minutes: 5));
    expect(
      warmup.exercises.first.plannedSets.single.duration,
      const Duration(minutes: 3),
    );
    expect(warmup.exercises.last.workDuration, const Duration(minutes: 2));
    expect(warmup.exercises.last.modality, ExerciseModality.timed);

    final openBook = template.blocks.last.exercises.single;
    expect(openBook.effectiveTargetSets, 4);
    expect(openBook.plannedSets.map((set) => set.reps), [6, 6]);
    expect(openBook.cues, ['Keep the knees stacked.']);
    expect(TodayWorkout.decode(_draft, localDate: _date), template);
  });

  test('the previous day’s draft and an empty inbox are hidden', () {
    expect(TodayWorkout.decode(_draft, localDate: '2026-12-20'), isNull);
    expect(TodayWorkout.decode(null, localDate: _date), isNull);
  });
}
