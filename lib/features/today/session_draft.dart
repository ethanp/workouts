import 'package:collection/collection.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_errors.dart';
import 'package:workouts/services/repositories/templates/llm_template_converter.dart';

const _uuid = Uuid();

/// Where an exercise sits in a draft. Names and ids repeat; positions don't.
class const DraftPosition(final int block, final int exercise) {
  @override
  bool operator ==(Object other) =>
      other is DraftPosition &&
      other.block == block &&
      other.exercise == exercise;

  @override
  int get hashCode => Object.hash(block, exercise);
}

enum DraftMark() {
  changed,
  added,
}

/// The numbers of an exercise's working sets that can be set by hand.
class const ExerciseNumbers({
  required final int sets,
  final int? reps,
  final int? seconds,
  final Weight? weight,
  required final int restSeconds,
}) {
  factory of(WorkoutExercise exercise) {
    final working = exercise.plannedSets.where((set) => set.isWorking).toList();
    final first = working.firstOrNull;
    return ExerciseNumbers(
      sets: working.isEmpty ? exercise.targetSets : working.length,
      reps: first?.reps,
      seconds: first?.duration?.inSeconds,
      weight: first?.weight,
      restSeconds: exercise.restDuration?.inSeconds ?? 0,
    );
  }

  /// [exercise] with the numbers that differ from its own applied to every
  /// working set. Warm-ups, and sets that differ among themselves in a number
  /// left alone, stay as they are.
  WorkoutExercise appliedTo(WorkoutExercise exercise) {
    final before = ExerciseNumbers.of(exercise);
    if (sets == before.sets &&
        reps == before.reps &&
        seconds == before.seconds &&
        weight == before.weight &&
        restSeconds == before.restSeconds) {
      return exercise;
    }
    final warmups = exercise.plannedSets.where((set) => set.isWarmup).toList();
    var working = exercise.plannedSets.where((set) => set.isWorking).toList();
    if (working.isEmpty) {
      working = List.filled(before.sets, const PlannedSet());
    }
    if (sets != before.sets && sets > 0) {
      working = [
        for (var index = 0; index < sets; index++)
          working[index < working.length ? index : working.length - 1],
      ];
    }
    working = [
      for (final set in working)
        set.copyWith(
          reps: reps == before.reps ? set.reps : reps,
          duration: seconds == before.seconds || seconds == null
              ? set.duration
              : Duration(seconds: seconds!),
          weight: weight == before.weight ? set.weight : weight,
        ),
    ];
    return exercise.copyWith(
      plannedSets: [...warmups, ...working],
      targetSets: warmups.length + working.length,
      restDuration: restSeconds == before.restSeconds
          ? exercise.restDuration
          : Duration(seconds: restSeconds),
    );
  }
}

extension PlanInShortWords on WorkoutExercise {
  /// "2 warm-up sets, then 3 x 5 @ 110 lb · rest 150 s".
  String get plan {
    final working = plannedSets.where((set) => set.isWorking).toList();
    final warmups = plannedSets.length - working.length;
    final rest = restDuration?.inSeconds ?? 0;
    final work = working.isEmpty ? prescription : _workingPlan(working);
    return [
      '${warmups == 0 ? '' : '$warmups warm-up ${warmups == 1 ? 'set' : 'sets'}, then '}'
          '$work${isUnilateral ? ' each side' : ''}',
      if (rest > 0) 'rest $rest s',
    ].join(' · ');
  }

  String _workingPlan(List<PlannedSet> working) {
    String amount(PlannedSet set) => set.reps != null
        ? '${set.reps}'
        : set.duration != null
        ? '${set.duration!.inSeconds} s'
        : '';
    String load(PlannedSet set) => (set.weight?.kilograms ?? 0) > 0
        ? ' @ ${set.weight!.inputValue(weightUnit)} ${weightUnit.label}'
        : '';
    final amounts = working.map(amount).toList();
    final loads = working.map(load).toList();
    if (amounts.toSet().length == 1 && loads.toSet().length == 1) {
      if (amounts.first.isEmpty) {
        return '${working.length} sets${loads.first}';
      }
      return '${working.length} x ${amounts.first}${loads.first}';
    }
    return [for (final set in working) '${amount(set)}${load(set)}'].join(', ');
  }
}

/// Today's plan while it is being settled. Every change returns a new draft
/// that says what differs; whatever a change does not name stays identical,
/// and only the blocks it touches get new minutes.
class SessionDraft(
  final WorkoutTemplate template, {
  final Map<DraftPosition, DraftMark> marks = const {},

  /// Names of the exercises the last change took out.
  final List<String> removed = const [],
}) {
  static const _secondsPerRep = 4;
  static const _setupSeconds = 30;

  int get exerciseCount =>
      template.blocks.map((block) => block.exercises.length).sum;

  WorkoutExercise? at(DraftPosition position) => template.blocks
      .elementAtOrNull(position.block)
      ?.exercises
      .elementAtOrNull(position.exercise);

  /// The row number of [position], counting from 1 across the draft.
  int rowOf(DraftPosition position) =>
      template.blocks
          .take(position.block)
          .map((block) => block.exercises.length)
          .sum +
      position.exercise +
      1;

  SessionDraft withNumbers(DraftPosition position, ExerciseNumbers numbers) =>
      _replaced(position, numbers.appliedTo);

  /// One place up or down, crossing into the neighboring block at an edge.
  SessionDraft moved(DraftPosition position, {required bool up}) {
    final exercise = at(position);
    if (exercise == null) return this;
    final lists = _exerciseLists();
    var block = position.block;
    var index = position.exercise + (up ? -1 : 1);
    lists[block].removeAt(position.exercise);
    if (index < 0) {
      if (block == 0) return this;
      block--;
      index = lists[block].length;
    } else if (index > lists[block].length) {
      if (block == lists.length - 1) return this;
      block++;
      index = 0;
    }
    lists[block].insert(index, exercise);
    return _rebuilt(lists, touched: {position.block, block});
  }

  /// A block left empty goes too. The last exercise of all stays.
  SessionDraft without(DraftPosition position) {
    final exercise = at(position);
    if (exercise == null || exerciseCount == 1) return this;
    final lists = _exerciseLists()
      ..[position.block].removeAt(position.exercise);
    return _rebuilt(lists, touched: {position.block}, removed: [exercise.name]);
  }

  /// Adds a library exercise at the end of a block, at [load] when it takes one.
  SessionDraft withAdded(int blockIndex, WorkoutExercise picked, Weight? load) {
    if (blockIndex < 0 || blockIndex >= template.blocks.length) return this;
    final lists = _exerciseLists()
      ..[blockIndex].add(_prescribed(picked, like: null, load: load));
    return _rebuilt(lists, touched: {blockIndex});
  }

  /// Puts a library exercise in this row, keeping the sets and rest.
  SessionDraft swapped(
    DraftPosition position,
    WorkoutExercise picked,
    Weight? load,
  ) => _replaced(
    position,
    (current) => _prescribed(picked, like: current, load: load),
  );

  /// Applies the coach's [changes], which number the rows as they are now.
  /// Loads of new and heavier work are limited as when a session is built, and
  /// what a sore ankle rules out is not let in.
  ///
  /// Throws [LlmException] when nothing would change or nothing would be left.
  SessionDraft revised(
    List<DraftChange> changes, {
    required WorkoutContext context,
  }) {
    final converter = LlmTemplateConverter(context.library);
    var row = 0;
    final blocks = [
      for (final block in template.blocks)
        [
          for (final exercise in block.exercises)
            _Row(++row, exercise, exercise),
        ],
    ];
    final rounds = [for (final block in template.blocks) block.rounds];
    final touched = <int>{};
    final removedNames = <String>[];
    final namesAnExercise = template.blocks.any(
      (block) => block.exercises.any(
        (exercise) => exercise.name
            .toLowerCase()
            .split(' ')
            .any(
              (word) =>
                  word.length >= 4 &&
                  context.request.words.toLowerCase().contains(word),
            ),
      ),
    );
    WorkoutContext contextFor(String name) =>
        namesAnExercise ? context : context.about(name);

    int blockHolding(int number) =>
        blocks.indexWhere((rows) => rows.any((held) => held.number == number));

    /// The block and index that come after row [number]; 0 is the start.
    DraftPosition? after(int number) {
      if (number == 0) return const DraftPosition(0, 0);
      final block = blockHolding(number);
      if (block < 0) return null;
      final index = blocks[block].indexWhere((held) => held.number == number);
      return DraftPosition(block, index + 1);
    }

    for (final change in changes) {
      switch (change) {
        case ReplaceRow(:final row, :final exercise):
          final block = blockHolding(row);
          if (block < 0 || !context.allowsExercise(exercise.name)) continue;
          final held = blocks[block].firstWhere((held) => held.number == row);
          final next = _changedTo(
            held.exercise,
            exercise,
            context: contextFor(held.exercise.name),
            converter: converter,
          );
          if (next == held.exercise ||
              next.name != held.exercise.name &&
                  !context.hasGearFor(exercise)) {
            continue;
          }
          held.exercise = next;
          touched.add(block);
        case RemoveRow(:final row):
          final block = blockHolding(row);
          if (block < 0) continue;
          final held = blocks[block].firstWhere((held) => held.number == row);
          held.isRemoved = true;
          removedNames.add(held.exercise.name);
          touched.add(block);
        case AddRow(:final afterRow, :final exercise):
          final place = after(afterRow);
          if (place == null ||
              !context.allowsExercise(exercise.name) ||
              !context.hasGearFor(exercise)) {
            continue;
          }
          blocks[place.block].insert(
            place.exercise,
            _Row(
              -1,
              converter.exercise(
                contextFor(exercise.name).withLimitedLoads(exercise),
              ),
              null,
            ),
          );
          touched.add(place.block);
        case MoveRow(:final row, :final afterRow):
          final from = blockHolding(row);
          if (from < 0 || row == afterRow) continue;
          final held = blocks[from].firstWhere((held) => held.number == row);
          final index = blocks[from].indexOf(held);
          blocks[from].removeAt(index);
          final place = after(afterRow);
          if (place == null) {
            blocks[from].insert(index, held);
            continue;
          }
          blocks[place.block].insert(place.exercise, held);
          held.moved = true;
          touched.addAll([from, place.block]);
        case RepeatBlock(:final row, rounds: final times):
          final block = blockHolding(row);
          if (block < 0 || times < 1 || times == rounds[block]) continue;
          rounds[block] = times;
          touched.add(block);
      }
    }

    if (touched.isEmpty) throw LlmException('The change altered nothing.');
    // Removed rows stayed until now: later changes may be placed by them.
    for (final rows in blocks) {
      rows.removeWhere((held) => held.isRemoved);
    }
    if (blocks.every((rows) => rows.isEmpty)) {
      throw LlmException('The change would leave nothing to do.');
    }

    final marks = <DraftPosition, DraftMark>{};
    var blockIndex = 0;
    for (final (source, rows) in blocks.indexed) {
      if (rows.isEmpty) continue;
      final isRepeatedDifferently =
          rounds[source] != template.blocks[source].rounds;
      for (final (index, held) in rows.indexed) {
        final mark = held.original == null
            ? DraftMark.added
            : isRepeatedDifferently ||
                  held.moved ||
                  held.exercise != held.original
            ? DraftMark.changed
            : null;
        if (mark != null) marks[DraftPosition(blockIndex, index)] = mark;
      }
      blockIndex++;
    }
    return _rebuilt(
      [
        for (final rows in blocks) [for (final held in rows) held.exercise],
      ],
      touched: touched,
      rounds: rounds,
      marks: marks,
      removed: removedNames,
    );
  }

  /// A copy under new ids, for changing a plan that came from the library.
  WorkoutTemplate copyForToday() => template.copyWith(
    id: _uuid.v4(),
    createdAt: null,
    updatedAt: null,
    blocks: [
      for (final block in template.blocks) block.copyWith(id: _uuid.v4()),
    ],
  );

  WorkoutExercise _changedTo(
    WorkoutExercise current,
    LlmExercise proposed, {
    required WorkoutContext context,
    required LlmTemplateConverter converter,
  }) {
    final isSameExercise =
        (converter.libraryEntryFor(proposed.name)?.name ?? proposed.name)
            .trim()
            .toLowerCase() ==
        current.name.toLowerCase();
    if (!isSameExercise) {
      return converter.exercise(context.withLimitedLoads(proposed));
    }

    double heaviest(List<PlannedSet> sets) =>
        sets.map((set) => set.weight?.kilograms ?? 0).maxOrNull ?? 0;
    final asked = _keepingUnaskedLoads(
      current,
      proposed,
      context.request.words,
    );
    // A load already in the draft was accepted; only heavier work is limited.
    final isHeavier =
        heaviest(asked.plannedSets) > heaviest(current.plannedSets) + 0.25;
    final sets = asked.plannedSets.isEmpty
        ? current.plannedSets
        : isHeavier
        ? context.withLimitedLoads(asked).plannedSets
        : asked.plannedSets;
    final rest = proposed.restSeconds == null
        ? current.restDuration
        : Duration(seconds: proposed.restSeconds!);
    if (const ListEquality<PlannedSet>().equals(sets, current.plannedSets) &&
        rest == current.restDuration) {
      return current;
    }
    return current.copyWith(
      plannedSets: sets,
      targetSets: sets.isEmpty ? current.targetSets : sets.length,
      restDuration: rest,
      prescription: proposed.prescription,
    );
  }

  static final _speaksOfLoad = RegExp(
    r'\d\s*(kg|lbs?|pounds?)\b|'
    r'\b(kg|lbs?|pounds?|weights?|load|heav\w*|light\w*|eas\w*|hard\w*)\b',
    caseSensitive: false,
  );

  /// The coach sometimes rewrites a load nobody mentioned, say to the one it
  /// would have suggested. Unless [words] speak of load or give the number,
  /// each set keeps its own.
  LlmExercise _keepingUnaskedLoads(
    WorkoutExercise current,
    LlmExercise proposed,
    String words,
  ) {
    final sets = current.plannedSets;
    if (sets.isEmpty || _speaksOfLoad.hasMatch(words)) return proposed;
    bool isGiven(Weight weight) => [
      for (final unit in WeightUnit.values) weight.inputValue(unit),
    ].any((number) => RegExp('\\b${RegExp.escape(number)}\\b').hasMatch(words));
    return proposed.copyWith(
      plannedSets: [
        for (final (index, set) in proposed.plannedSets.indexed)
          set.weight != null && isGiven(set.weight!)
              ? set
              : set.copyWith(
                  weight: sets[index < sets.length ? index : sets.length - 1]
                      .weight,
                ),
      ],
    );
  }

  /// [picked] with working sets like those of [like], or two easy ones, in the
  /// measure it is done in.
  WorkoutExercise _prescribed(
    WorkoutExercise picked, {
    required WorkoutExercise? like,
    required Weight? load,
  }) {
    final numbers = like == null ? null : ExerciseNumbers.of(like);
    final isTimed = picked.setMetricsStyle.name == 'durationOnly';
    final sets = numbers?.sets ?? 2;
    final planned = PlannedSet(
      reps: isTimed ? null : numbers?.reps ?? 8,
      duration: isTimed ? Duration(seconds: numbers?.seconds ?? 30) : null,
      weight: load,
    );
    return picked.copyWith(
      plannedSets: List.filled(sets, planned),
      targetSets: sets,
      restDuration: like?.restDuration ?? const Duration(seconds: 60),
      prescription: '$sets sets',
    );
  }

  SessionDraft _replaced(
    DraftPosition position,
    WorkoutExercise Function(WorkoutExercise) change,
  ) {
    final current = at(position);
    if (current == null) return this;
    final next = change(current);
    if (next == current) return this;
    final lists = _exerciseLists();
    lists[position.block][position.exercise] = next;
    return _rebuilt(lists, touched: {position.block});
  }

  List<List<WorkoutExercise>> _exerciseLists() => [
    for (final block in template.blocks) [...block.exercises],
  ];

  SessionDraft _rebuilt(
    List<List<WorkoutExercise>> lists, {
    required Set<int> touched,
    List<int>? rounds,
    Map<DraftPosition, DraftMark> marks = const {},
    List<String> removed = const [],
  }) {
    final blocks = <WorkoutBlock>[];
    for (final (index, block) in template.blocks.indexed) {
      if (lists[index].isEmpty) continue;
      if (!touched.contains(index)) {
        blocks.add(block);
        continue;
      }
      final times = rounds?[index] ?? block.rounds;
      blocks.add(
        block.copyWith(
          exercises: lists[index],
          rounds: times,
          targetDuration: _timeFor(lists[index], times),
        ),
      );
    }
    return SessionDraft(
      template.copyWith(blocks: blocks),
      marks: marks,
      removed: removed,
    );
  }

  /// Sets, their work and rest, and setup, rounded up to whole minutes.
  Duration _timeFor(List<WorkoutExercise> exercises, int rounds) {
    var seconds = 0;
    for (final exercise in exercises) {
      final rest = exercise.restDuration?.inSeconds ?? 0;
      seconds += exercise.setupDuration?.inSeconds ?? _setupSeconds;
      final sets = exercise.plannedSets.isEmpty
          ? List.filled(exercise.targetSets, const PlannedSet())
          : exercise.plannedSets;
      for (final set in sets) {
        final work =
            set.duration?.inSeconds ?? (set.reps ?? 8) * _secondsPerRep;
        seconds += (work + rest) * exercise.sidesPerSet;
      }
    }
    return Duration(minutes: (seconds * rounds / 60).ceil());
  }
}

/// An exercise while changes are applied, still known by its old row number.
class _Row(
  final int number,
  var WorkoutExercise exercise,

  /// Null for an added one.
  final WorkoutExercise? original,
) {
  bool moved = false;
  bool isRemoved = false;
}
