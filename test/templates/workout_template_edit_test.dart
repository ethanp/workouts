import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_template_edit.dart';
import 'package:workouts/models/workout_template_spec.dart';

const _templateId = 'seed-template-not-a-uuid';

Map<String, dynamic> _strengthSpec() => {
  'name': 'Strength day',
  'goal': 'Get stronger.',
  'blocks': [
    {
      'title': 'Warm-up',
      'type': 'warmup',
      'targetSeconds': 300,
      'exercises': [
        {'name': 'Easy march', 'durationSeconds': 180, 'restSeconds': 10},
      ],
    },
    {
      'title': 'Strength',
      'type': 'strength',
      'targetSeconds': 1800,
      'exercises': [
        {
          'name': 'Leg curl',
          'reps': 10,
          'weightKg': 27.0,
          'sets': 2,
          'restSeconds': 75,
        },
        {
          'name': 'Row',
          'reps': 8,
          'weightKg': 22.0,
          'sets': 3,
          'restSeconds': 90,
        },
        {
          'name': 'Calf raise',
          'reps': 12,
          'sets': 2,
          'restSeconds': 60,
          'cues': ['Pause at the top'],
        },
      ],
    },
  ],
};

WorkoutTemplate _edited(List<Map<String, dynamic>> operations) =>
    WorkoutTemplateSpec.decode(
      WorkoutTemplateEdit(operations).applyTo(_strengthSpec()),
      templateId: _templateId,
    );

List<String> _strengthNames(WorkoutTemplate template) =>
    template.blocks.last.exercises.map((exercise) => exercise.name).toList();

void main() {
  test('replacing an exercise keeps its neighbours and order', () {
    final template = _edited([
      {
        'op': 'replaceExercise',
        'block': 'strength',
        'exercise': 'leg curl',
        'with': {
          'name': 'Romanian deadlift',
          'reps': 8,
          'weightKg': 43.0,
          'sets': 2,
          'restSeconds': 90,
        },
      },
    ]);
    expect(_strengthNames(template), [
      'Romanian deadlift',
      'Row',
      'Calf raise',
    ]);
    expect(template.blocks.last.exercises.last.cues, ['Pause at the top']);
  });

  test('operations apply in order, and blocks can be addressed by number', () {
    final template = _edited([
      {
        'op': 'addExercise',
        'block': 2,
        'position': 1,
        'exercise': {'name': 'Squat', 'reps': 5, 'sets': 3, 'restSeconds': 120},
      },
      {'op': 'removeExercise', 'block': 2, 'exercise': 'Leg curl'},
      {
        'op': 'moveExercise',
        'block': 2,
        'exercise': 'Calf raise',
        'position': 1,
      },
    ]);
    expect(_strengthNames(template), ['Calf raise', 'Squat', 'Row']);
  });

  test('changing a load leaves everything else about the exercise', () {
    final template = _edited([
      {
        'op': 'updateExercise',
        'block': 'Strength',
        'exercise': 'Row',
        'changes': {'weightKg': 25.0, 'equipment': 'Cable'},
      },
    ]);
    final row = template.blocks.last.exercises[1];
    expect(row.plannedSets.map((set) => set.weight), [
      Weight.kilograms(25),
      Weight.kilograms(25),
      Weight.kilograms(25),
    ]);
    expect(row.equipment, 'Cable');
    expect(row.restDuration, const Duration(seconds: 90));
  });

  test('sets that differ replace the uniform sets, and the reverse', () {
    final withWarmup = _edited([
      {
        'op': 'updateExercise',
        'block': 'Strength',
        'exercise': 'Row',
        'changes': {
          'plannedSets': [
            {'type': 'warmup', 'reps': 8, 'weightKg': 10.0},
            {'type': 'working', 'reps': 8, 'weightKg': 22.0},
          ],
        },
      },
    ]);
    expect(withWarmup.blocks.last.exercises[1].warmupSetCount, 1);

    final backToUniform = WorkoutTemplateSpec.decode(
      WorkoutTemplateEdit([
        {
          'op': 'updateExercise',
          'block': 'Strength',
          'exercise': 'Row',
          'changes': {'reps': 6, 'weightKg': 30.0, 'sets': 4},
        },
      ]).applyTo(WorkoutTemplateSpec.encode(withWarmup)),
      templateId: _templateId,
    );
    expect(backToUniform.blocks.last.exercises[1].warmupSetCount, 0);
    expect(backToUniform.blocks.last.exercises[1].plannedSets, hasLength(4));
  });

  test('a timed exercise can become rep-based', () {
    final template = _edited([
      {
        'op': 'updateExercise',
        'block': 'Warm-up',
        'exercise': 'Easy march',
        'changes': {'reps': 20},
      },
    ]);
    expect(template.blocks.first.exercises.single.plannedSets.single.reps, 20);
  });

  test('template and block details change, and blocks come and go', () {
    final template = _edited([
      {
        'op': 'updateTemplate',
        'changes': {'name': 'Barbell day', 'notes': 'Legs first.'},
      },
      {
        'op': 'updateBlock',
        'block': 'Strength',
        'changes': {'targetSeconds': 2400},
      },
      {
        'op': 'addBlock',
        'position': 1,
        'block': {
          'title': 'Activation',
          'type': 'warmup',
          'targetSeconds': 120,
          'exercises': [
            {'name': 'Bird dog', 'reps': 6, 'restSeconds': 0},
          ],
        },
      },
      {'op': 'removeBlock', 'block': 'Warm-up'},
    ]);
    expect(template.name, 'Barbell day');
    expect(template.notes, 'Legs first.');
    expect(template.blocks.map((block) => block.title), [
      'Activation',
      'Strength',
    ]);
    expect(template.blocks.last.targetDuration, const Duration(minutes: 40));
  });

  test('the original spec is never modified', () {
    final spec = _strengthSpec();
    WorkoutTemplateEdit([
      {'op': 'removeExercise', 'block': 'Strength', 'exercise': 'Row'},
    ]).applyTo(spec);
    expect(spec, _strengthSpec());
  });

  test('a failing operation names itself and what was available', () {
    expect(
      () => _edited([
        {'op': 'removeExercise', 'block': 'Strength', 'exercise': 'Row'},
        {'op': 'removeExercise', 'block': 'Strength', 'exercise': 'Squat'},
      ]),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          allOf(
            contains('operations[1].exercise'),
            contains('"Squat" not found'),
            contains('"Leg curl"'),
          ),
        ),
      ),
    );
  });

  test('bad operations are rejected, not skipped', () {
    expect(
      () => _edited([
        {'op': 'shuffle'},
      ]),
      throwsArgumentError,
    );
    expect(
      () => _edited([
        {
          'op': 'updateTemplate',
          'changes': {'blocks': <Object>[]},
        },
      ]),
      throwsArgumentError,
    );
    expect(
      () => _edited([
        {'op': 'moveExercise', 'block': 2, 'exercise': 'Row', 'position': 9},
      ]),
      throwsArgumentError,
    );
    expect(
      () => _edited([
        {'op': 'moveExercise', 'block': 2, 'exercise': 'Row'},
      ]),
      throwsArgumentError,
    );
  });

  test('a template cannot be edited down to an empty block', () {
    expect(
      () => _edited([
        {'op': 'removeExercise', 'block': 'Warm-up', 'exercise': 'Easy march'},
      ]),
      throwsArgumentError,
    );
  });
}
