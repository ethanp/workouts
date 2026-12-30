import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/models/workout_template_spec.dart';

const _templateId = '2ee970e6-223a-4d17-ae99-f986e572c71c';

Map<String, dynamic> _spec({Map<String, dynamic>? exercise}) => {
  'name': 'Full-body mobility',
  'goal': 'Move slowly.',
  'blocks': [
    {
      'title': 'Warm-up',
      'type': 'warmup',
      'targetSeconds': 300,
      'exercises': [
        {'name': 'Easy march', 'durationSeconds': 180, 'restSeconds': 10},
        {'name': 'Brisk march', 'durationSeconds': 120, 'restSeconds': 15},
      ],
    },
    {
      'title': 'Mobility',
      'type': 'mobility',
      'targetSeconds': 300,
      'exercises': [
        exercise ??
            {
              'name': 'Open book',
              'reps': 6,
              'sets': 2,
              'sidedness': 'oneSideAtATime',
              'restSeconds': 20,
              'cues': ['Keep the knees stacked.'],
            },
      ],
    },
  ],
};

void main() {
  test('a spec refuses a way of working the sides that does not exist', () {
    expect(
      () => WorkoutTemplateSpec.decode(
        _spec(
          exercise: {
            'name': 'Dead Bug',
            'reps': 6,
            'sidedness': 'both',
            'restSeconds': 20,
          },
        ),
        templateId: _templateId,
      ),
      throwsArgumentError,
    );
  });

  test('a spec keeps order, timed intervals, rest, and per-side sets', () {
    final template = WorkoutTemplateSpec.decode(
      _spec(),
      templateId: _templateId,
    );
    final warmup = template.blocks.first;
    expect(warmup.exercises.map((exercise) => exercise.name), [
      'Easy march',
      'Brisk march',
    ]);
    expect(warmup.targetDuration, const Duration(minutes: 5));
    expect(warmup.exercises.last.workDuration, const Duration(minutes: 2));
    expect(warmup.exercises.last.restDuration, const Duration(seconds: 15));
    expect(warmup.exercises.last.modality, ExerciseModality.timed);

    final openBook = template.blocks.last.exercises.single;
    expect(openBook.effectiveTargetSets, 4);
    expect(openBook.plannedSets.map((set) => set.reps), [6, 6]);
    expect(openBook.restDuration, const Duration(seconds: 20));
    expect(openBook.cues, ['Keep the knees stacked.']);
    expect(
      WorkoutTemplateSpec.decode(_spec(), templateId: _templateId),
      template,
    );
  });

  test('swapping the exercise in a slot never reuses the old exercise id', () {
    final original = WorkoutTemplateSpec.decode(
      _spec(),
      templateId: _templateId,
    );
    final swapped = WorkoutTemplateSpec.decode(
      _spec(exercise: {'name': 'Cat cow', 'reps': 8, 'restSeconds': 15}),
      templateId: _templateId,
    );
    expect(
      swapped.blocks.last.exercises.single.id,
      isNot(original.blocks.last.exercises.single.id),
    );
    expect(
      swapped.blocks.last.exercises.single.id,
      WorkoutExercise.libraryIdFor('Cat cow'),
    );
  });

  test('a muscle group round-trips, may be left out, and must be known', () {
    WorkoutTemplate decodeWith(Map<String, dynamic> muscleGroup) =>
        WorkoutTemplateSpec.decode(
          _spec(
            exercise: {
              'name': 'Push-ups',
              'reps': 8,
              'restSeconds': 60,
              ...muscleGroup,
            },
          ),
          templateId: _templateId,
        );
    MuscleGroup? decodedGroup(WorkoutTemplate template) =>
        template.blocks.last.exercises.single.muscleGroup;

    final template = decodeWith({'muscleGroup': 'chest'});
    expect(decodedGroup(template), MuscleGroup.chest);
    expect(
      WorkoutTemplateSpec.decode(
        WorkoutTemplateSpec.encode(template),
        templateId: _templateId,
      ),
      template,
    );
    expect(decodedGroup(decodeWith({})), isNull);
    expect(() => decodeWith({'muscleGroup': 'pecs'}), throwsArgumentError);
  });

  test('a template whose id is not a uuid still decodes', () {
    final template = WorkoutTemplateSpec.decode(
      _spec(),
      templateId: 'seed-template-full-gym-session-0001',
    );
    expect(template.blocks.map((block) => block.id).toSet(), hasLength(2));
  });

  test('every exercise must state its rest', () {
    final exercise = {'name': 'Open book', 'reps': 6};
    expect(
      () => WorkoutTemplateSpec.decode(
        _spec(exercise: exercise),
        templateId: _templateId,
      ),
      throwsA(
        isA<ArgumentError>().having(
          (error) => error.message,
          'message',
          contains('restSeconds is required'),
        ),
      ),
    );
  });

  test('an exercise needs exactly one of reps and durationSeconds', () {
    final exercise = {
      'name': 'Open book',
      'reps': 6,
      'durationSeconds': 30,
      'restSeconds': 10,
    };
    expect(
      () => WorkoutTemplateSpec.decode(
        _spec(exercise: exercise),
        templateId: _templateId,
      ),
      throwsArgumentError,
    );
  });

  test('reading a template and writing it back loses nothing', () {
    final exercise = {
      'name': 'Goblet squat',
      'modality': 'reps',
      'plannedSets': [
        {'type': 'warmup', 'reps': 8, 'weightKg': 12.0},
        {'type': 'working', 'reps': 8, 'weightKg': 20.0},
        {'type': 'working', 'reps': 6, 'weightKg': 24.0},
      ],
      'restSeconds': 90,
      'equipment': 'Kettlebell',
    };
    final template = WorkoutTemplateSpec.decode(
      _spec(exercise: exercise),
      templateId: _templateId,
    );
    final squat = template.blocks.last.exercises.single;
    expect(squat.warmupSetCount, 1);
    expect(squat.plannedSets.last.weight, Weight.kilograms(24));

    final encoded = WorkoutTemplateSpec.encode(template);
    final roundTripped = WorkoutTemplateSpec.decode(
      encoded,
      templateId: _templateId,
    );
    expect(roundTripped, template);
  });
}
