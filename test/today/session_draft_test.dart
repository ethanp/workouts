import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';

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

AdjustRow _adjust(int row, Map<String, Object?> changes, {Object? set}) =>
    AdjustRow(row, ExercisePatch.fromJson(changes, set: set));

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
      // A replacement that gives no numbers keeps the row's.
      const ReplaceRow(
        2,
        LlmExercise(name: 'thoracic rotation', prescription: ''),
      ),
      _adjust(4, {'durationSeconds': 180}),
      const RemoveRow(3),
      // Says what is already so, which is not a change.
      _adjust(1, {'sets': 2, 'durationSeconds': 60, 'restSeconds': 30}),
    ], context: _says('thoracic rotation for circles, longer breathing'));

    expect(_names(after), [
      'Chin Retractions, Thoracic Rotation',
      'Box Breathing',
    ]);
    expect(after.at(const DraftPosition(0, 1))!.plan, '2 x 60 s · rest 30 s');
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

  test('a row restated as itself does not spoil the other changes', () {
    final before = _draft();
    final after = before.revised([
      ReplaceRow(1, _proposed('chin retractions')),
      ReplaceRow(2, _proposed('Cloud Hands')),
      ReplaceRow(4, _proposed('Box Breathing', seconds: 90)),
    ], context: _says('less strength, more balance'));

    expect(_names(after), [
      'Chin Retractions, Cloud Hands',
      'Chin Retractions, Box Breathing',
    ]);
    expect(
      after.at(const DraftPosition(0, 0)),
      same(before.at(const DraftPosition(0, 0))),
    );
    // Restated with other numbers, it takes the numbers.
    expect(after.at(const DraftPosition(1, 1))!.plan, '2 x 90 s · rest 30 s');
    expect(after.marks.keys, [
      const DraftPosition(0, 1),
      const DraftPosition(1, 1),
    ]);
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

  /// Two warm-ups, then three working sets at 135 lb.
  final squat = _timed('Back Squat').copyWith(
    targetSets: 5,
    plannedSets: [
      for (final load in [45, 95])
        PlannedSet(
          type: PlannedSetType.warmup,
          reps: 5,
          weight: Weight.pounds(load.toDouble()),
        ),
      for (var set = 0; set < 3; set++)
        PlannedSet(reps: 5, weight: Weight.pounds(135)),
    ],
  );

  SessionDraft squatDraft(Map<String, Object?> changes, {Object? set}) =>
      SessionDraft(
        _draft().template.copyWith(
          blocks: [
            _block('main', [squat]),
          ],
        ),
      ).revised([
        _adjust(1, changes, set: set),
      ], context: _says('change the squat'));

  WorkoutExercise adjustedSquat(Map<String, Object?> changes, {Object? set}) =>
      squatDraft(changes, set: set).at(const DraftPosition(0, 0))!;

  test('a field a patch leaves out stays exactly as it was', () {
    final four = adjustedSquat({'sets': 4});

    expect(four.plannedSets.take(5), squat.plannedSets);
    expect(four.plannedSets.last, squat.plannedSets.last);
    expect(four.plannedSets, hasLength(6));
    expect(four.restDuration, squat.restDuration);
    expect(adjustedSquat({'restSeconds': 90}).plannedSets, squat.plannedSets);
  });

  test('one working set can change alone', () {
    final last = adjustedSquat({'reps': 8}, set: 'last');

    expect(last.plannedSets.map((set) => set.reps), [5, 5, 5, 5, 8]);
    expect(
      adjustedSquat({'reps': 8, 'set': 'last'}).plannedSets,
      last.plannedSets,
    );
    expect(() => squatDraft({'reps': 8}, set: 4), throwsA(isA<LlmException>()));
  });

  test('a patch that makes work heavier is held to the load limit', () {
    final heavy = adjustedSquat({'weightKg': 200}, set: 'last');

    expect(heavy.plannedSets.take(4), squat.plannedSets.take(4));
    expect(heavy.plannedSets.last.weight!.kilograms, lessThan(100));
  });

  test('a longer session written out row by row adds what is past the end', () {
    final after = _draft().revised([
      ReplaceRow(2, _proposed('Cloud Hands')),
      ReplaceRow(5, _proposed('Skater Step')),
      // Already in the plan, so it is not added again.
      ReplaceRow(6, _proposed('Box Breathing')),
    ], context: _says('more balance'));

    expect(_names(after), [
      'Chin Retractions, Cloud Hands',
      'Chin Retractions, Box Breathing, Skater Step',
    ]);
    expect(after.marks[const DraftPosition(1, 2)], DraftMark.added);
  });

  test('a number given as null is not a change', () {
    final kept = adjustedSquat({'sets': null, 'reps': 8});
    expect(kept.plannedSets.where((set) => set.isWorking), hasLength(3));
  });

  test('an unknown field, or only a row restated, is refused', () {
    expect(() => _adjust(1, {'tempo': 3}), throwsFormatException);
    expect(
      () => _draft().revised([
        ReplaceRow(1, _proposed('gentle chin retraction')),
      ], context: _says('something')),
      throwsA(isA<LlmException>()),
    );
  });

  group('rows the coach adds', () {
    const rows = 'Chin Retractions, Shoulder Circles';
    const later = 'Chin Retractions, Box Breathing';
    List<String> revised(List<DraftChange> changes) =>
        _names(_draft().revised(changes, context: _says('add some')));

    test('keep their order when each follows the one before', () {
      expect(
        revised([
          AddRow(4, _proposed('Wall Angels')),
          AddRow(5, _proposed('Dead Bug')),
          AddRow(6, _proposed('Bird Dog')),
        ]),
        [rows, '$later, Wall Angels, Dead Bug, Bird Dog'],
      );
    });

    test('keep their order when all follow one row', () {
      expect(
        revised([
          AddRow(1, _proposed('Wall Angels')),
          AddRow(1, _proposed('Dead Bug')),
        ]),
        ['Chin Retractions, Wall Angels, Dead Bug, Shoulder Circles', later],
      );
    });

    test('can make a new part without joining another block', () {
      final after = _draft().revised([
        AddRow(
          4,
          _proposed('Back Squat'),
          newBlock: const NewDraftBlock('Gym strength'),
        ),
        AddRow(
          4,
          _proposed('Cable Row'),
          newBlock: const NewDraftBlock('Gym strength'),
        ),
        AddRow(6, _proposed('Bench Press')),
      ], context: _says('the gym part'));

      expect(_names(after), [
        rows,
        later,
        'Back Squat, Cable Row, Bench Press',
      ]);
      expect(after.template.blocks.last.title, 'Gym strength');
      expect(after.template.blocks.last.type, WorkoutBlockType.strength);
      expect(after.template.blocks.take(2), _draft().template.blocks);
      expect(after.marks.values, everyElement(DraftMark.added));
      expect(after.marks, hasLength(3));
    });

    test('can make a new first part while other rows change', () {
      final after = _draft().revised([
        AddRow(
          0,
          _proposed('Wall Angels'),
          newBlock: const NewDraftBlock('Warm up'),
        ),
        _adjust(3, {'durationSeconds': 30}),
      ], context: _says('warm up first'));

      expect(_names(after), ['Wall Angels', rows, later]);
      expect(after.template.blocks[1], _draft().template.blocks.first);
      expect(after.positionOfRow(3), const DraftPosition(2, 0));
      expect(after.marks[const DraftPosition(2, 0)], DraftMark.changed);
    });

    test('splits rows already there into a block of their own', () {
      final after = _draft().revised(const [
        MoveRow(2, 2, newBlock: NewDraftBlock('Shoulders')),
        MoveRow(4, 2, newBlock: NewDraftBlock('Shoulders')),
      ], context: _says('give those their own block'));

      expect(_names(after), [
        'Chin Retractions',
        'Shoulder Circles, Box Breathing',
        'Chin Retractions',
      ]);
      expect(after.template.blocks[1].title, 'Shoulders');
      expect(after.template.blocks[1].type, WorkoutBlockType.core);
      expect(after.marks, {
        const DraftPosition(1, 0): DraftMark.changed,
        const DraftPosition(1, 1): DraftMark.changed,
      });
    });

    test('keeps several new blocks in the order named', () {
      final after = _draft().revised([
        AddRow(
          2,
          _proposed('Dead Bug'),
          newBlock: const NewDraftBlock('Core', type: WorkoutBlockType.core),
        ),
        AddRow(
          2,
          _proposed('Wall Angels'),
          newBlock: const NewDraftBlock(
            'Reach',
            type: WorkoutBlockType.mobility,
          ),
        ),
      ], context: _says('add two blocks'));

      expect(
        [for (final block in after.template.blocks) block.title],
        ['first', 'Core', 'Reach', 'second'],
      );
      expect(after.template.blocks[2].type, WorkoutBlockType.mobility);
    });

    test('never joins a block that happens to have the same title', () {
      final after = _draft().revised([
        AddRow(
          4,
          _proposed('Dead Bug'),
          newBlock: const NewDraftBlock('second'),
        ),
      ], context: _says('another block'));

      expect(after.template.blocks, hasLength(3));
    });
  });
}
