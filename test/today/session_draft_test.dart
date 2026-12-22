import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_errors.dart';

import '../support/made_up_people.dart';

WorkoutExercise _timed(String name, {int seconds = 60}) => WorkoutExercise(
  id: name,
  name: name,
  modality: ExerciseModality.mobility,
  prescription: '2 sets',
  targetSets: 2,
  restDuration: const Duration(seconds: 30),
  plannedSets: List.filled(2, PlannedSet(duration: Duration(seconds: seconds))),
);

WorkoutBlock _block(String id, List<WorkoutExercise> exercises) => WorkoutBlock(
  id: id,
  type: WorkoutBlockType.core,
  title: id,
  targetDuration: const Duration(minutes: 9),
  exercises: exercises,
);

/// The same name sits in both blocks.
SessionDraft _draft() => SessionDraft(
  WorkoutTemplate(
    id: 'draft',
    name: 'Neck mobility',
    goal: 'Mobility',
    request: '10 mins neck mobility',
    blocks: [
      _block('first', [_timed('Chin Retractions'), _timed('Shoulder Circles')]),
      _block('second', [_timed('Chin Retractions'), _timed('Box Breathing')]),
    ],
  ),
);

WorkoutContext _says(String words) => WorkoutContext(
  request: SessionRequest(words: words),
  history: MadeUpPerson.d().history,
);

List<String> _names(SessionDraft draft) => [
  for (final block in draft.template.blocks)
    block.exercises.map((exercise) => exercise.name).join(', '),
];

LlmExercise _proposed(String name, {int seconds = 60}) => LlmExercise(
  name: name,
  prescription: '2 sets',
  plannedSets: List.filled(2, PlannedSet(duration: Duration(seconds: seconds))),
  restSeconds: 30,
);

void main() {
  test('new numbers change one exercise and only its block minutes', () {
    final before = _draft();
    const position = DraftPosition(1, 0);
    final exercise = before.at(position)!;
    final after = before.withNumbers(
      position,
      const ExerciseNumbers(sets: 3, seconds: 45, restSeconds: 15),
    );

    final changed = after.at(position)!;
    expect(changed.plannedSets, hasLength(3));
    expect(changed.plannedSets.first.duration, const Duration(seconds: 45));
    expect(changed.plan, '3 x 45 s · rest 15 s');
    expect(after.at(const DraftPosition(0, 0)), exercise);
    expect(after.template.blocks.first, before.template.blocks.first);
    // Block two: (30 + 3 x 60) + (30 + 2 x 90) seconds.
    expect(after.template.blocks.last.targetDuration.inMinutes, 7);
  });

  test('unchanged numbers leave warm-ups and uneven sets alone', () {
    final uneven = _timed('Carry').copyWith(
      plannedSets: const [
        PlannedSet(type: PlannedSetType.warmup, reps: 10),
        PlannedSet(reps: 8),
        PlannedSet(reps: 6),
      ],
    );
    expect(ExerciseNumbers.of(uneven).appliedTo(uneven), uneven);
    expect(uneven.plan, '1 warm-up set, then 8, 6 · rest 30 s');
  });

  test('moving crosses blocks and removing the last takes the block', () {
    final draft = _draft();
    expect(_names(draft.moved(const DraftPosition(0, 1), up: false)), [
      'Chin Retractions',
      'Shoulder Circles, Chin Retractions, Box Breathing',
    ]);
    expect(draft.moved(const DraftPosition(0, 0), up: true), same(draft));
    expect(draft.moved(const DraftPosition(1, 1), up: false), same(draft));

    final one = draft.without(const DraftPosition(1, 0));
    expect(one.removed, ['Chin Retractions']);
    final none = one.without(const DraftPosition(1, 0));
    expect(none.template.blocks.map((block) => block.title), ['first']);
    final last = none.without(const DraftPosition(0, 0));
    expect(last.without(const DraftPosition(0, 0)), same(last));
  });

  test('a library exercise can be added and swapped in', () {
    const picked = WorkoutExercise(
      id: 'bird-dog',
      name: 'Bird Dog',
      modality: ExerciseModality.reps,
      prescription: '',
      targetSets: 1,
    );
    final added = _draft().withAdded(0, picked, null);
    expect(added.at(const DraftPosition(0, 2))!.plan, '2 x 8 · rest 60 s');
    expect(added.template.minutes, greaterThan(0));

    final swapped = _draft().swapped(
      const DraftPosition(0, 1),
      picked,
      Weight.kilograms(16),
    );
    expect(swapped.at(const DraftPosition(0, 1))!.name, 'Bird Dog');
    expect(swapped.at(const DraftPosition(0, 1))!.plannedSets, hasLength(2));
    expect(swapped.template.blocks.last, _draft().template.blocks.last);
  });

  test('a change in words touches only the rows it names', () {
    final before = _draft();
    final after = before.revised([
      ReplaceRow(2, _proposed('thoracic rotation')),
      ReplaceRow(4, _proposed('Box Breathing', seconds: 180)),
      const RemoveRow(3),
      // Says nothing new, so it must not count as a change.
      ReplaceRow(1, _proposed('Chin Retractions')),
    ], context: _says('thoracic rotation for circles, longer breathing'));

    expect(_names(after), [
      'Chin Retractions, Thoracic Rotation',
      'Box Breathing',
    ]);
    expect(
      after.at(const DraftPosition(0, 0)),
      same(before.at(const DraftPosition(0, 0))),
    );
    expect(after.marks, {
      const DraftPosition(0, 1): DraftMark.changed,
      const DraftPosition(1, 0): DraftMark.changed,
    });
    expect(after.removed, ['Chin Retractions']);
  });

  test('added and moved rows are marked', () {
    final after = _draft().revised([
      AddRow(0, _proposed('neck circles')),
      const MoveRow(4, 1),
      // Rows are numbered as shown, so a removed one still places others.
      const RemoveRow(3),
      AddRow(3, _proposed('dead bug')),
    ], context: _says('neck circles first, breathe earlier, dead bugs last'));

    expect(_names(after), [
      'Neck Circles, Chin Retractions, Box Breathing, Shoulder Circles',
      'Dead Bug',
    ]);
    expect(after.marks, {
      const DraftPosition(0, 0): DraftMark.added,
      const DraftPosition(0, 2): DraftMark.changed,
      const DraftPosition(1, 0): DraftMark.added,
    });
    expect(after.removed, ['Chin Retractions']);
  });

  test('changes that alter nothing or leave nothing are refused', () {
    final context = _says('something');
    expect(
      () => _draft().revised([const RemoveRow(99)], context: context),
      throwsA(isA<LlmException>()),
    );
    expect(
      () => _draft().revised([
        for (var row = 1; row <= 4; row++) RemoveRow(row),
      ], context: context),
      throwsA(isA<LlmException>()),
    );
  });

  test('a load nobody mentioned stays; a stated one is taken', () {
    final squat = _timed('Back Squat').copyWith(
      plannedSets: List.filled(
        3,
        PlannedSet(reps: 5, weight: Weight.pounds(135)),
      ),
    );
    final draft = SessionDraft(
      _draft().template.copyWith(
        blocks: [
          _block('main', [squat]),
        ],
      ),
    );
    final rewritten = ReplaceRow(
      1,
      LlmExercise(
        name: 'Back Squat',
        prescription: '4 x 5',
        plannedSets: List.filled(
          4,
          PlannedSet(reps: 5, weight: Weight.pounds(100)),
        ),
        restSeconds: 30,
      ),
    );
    List<int> pounds(String words) => [
      for (final set
          in draft
              .revised([rewritten], context: _says(words))
              .at(const DraftPosition(0, 0))!
              .plannedSets)
        set.weight!.pounds.round(),
    ];

    expect(pounds('make the squat 4 sets'), [135, 135, 135, 135]);
    expect(pounds('4 sets of squat at 100'), [100, 100, 100, 100]);
    expect(pounds('4 sets, a bit lighter'), [100, 100, 100, 100]);
  });
}
