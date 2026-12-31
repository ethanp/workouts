import 'package:collection/collection.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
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
          '$work${sidedness.planSuffix}',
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

  /// A new sentence on why the plan fits; null when the last change gave none.
  final String? reason,

  /// Where the rows of the draft before the coach's change sit now, by their
  /// number then. Null for a draft the coach did not change.
  final Map<int, DraftPosition>? _positionsByFormerRow,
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

  /// Where the row numbered [row] is now; null once it is gone. After a
  /// coach's change, [row] counts as in the draft the coach was shown.
  DraftPosition? positionOfRow(int row) {
    if (_positionsByFormerRow case final positions?) return positions[row];
    var number = 0;
    for (final (blockIndex, block) in template.blocks.indexed) {
      for (var index = 0; index < block.exercises.length; index++) {
        if (++number == row) return DraftPosition(blockIndex, index);
      }
    }
    return null;
  }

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
    // Parallel to [blocks], growing with them when a change starts a block.
    final bases = [...template.blocks];
    final rounds = [for (final block in template.blocks) block.rounds];
    final titles = [for (final block in template.blocks) block.title];
    final addedAfter = <int, _Row>{};
    _Row? lastAdded;
    var newName = template.name;
    String? newReason;
    // The rows themselves, which stay put when a new block shifts the others.
    final touched = Set<List<_Row>>.identity();
    final removedNames = <String>[];
    final leftOut = <String>[];
    bool isLeftOut(LlmExercise proposed) {
      final String? why = context.whyLeftOut(proposed);
      if (why != null) leftOut.add(why);
      return why != null;
    }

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

    final newBlocks = <String, List<_Row>>{};

    /// The rows of [newBlock], which the first to name it puts after
    /// [preceding], or first when that is null. Blocks made after the same one
    /// keep the order they were named in.
    List<_Row> rowsOfNewBlock(
      NewDraftBlock newBlock, {
      required List<_Row>? preceding,
      required WorkoutBlockType type,
    }) => newBlocks.putIfAbsent(newBlock.title, () {
      var index = preceding == null ? 0 : blocks.indexOf(preceding) + 1;
      while (index < blocks.length &&
          newBlocks.values.any((made) => identical(made, blocks[index]))) {
        index++;
      }
      final made = <_Row>[];
      blocks.insert(index, made);
      bases.insert(
        index,
        WorkoutBlock(
          id: _uuid.v4(),
          type: newBlock.type ?? type,
          title: newBlock.title,
          targetDuration: Duration.zero,
          exercises: const [],
        ),
      );
      rounds.insert(index, 1);
      titles.insert(index, newBlock.title);
      return made;
    });

    /// The block and index that come after row [number]; 0 is the start.
    DraftPosition after(int number) {
      if (number == 0) return const DraftPosition(0, 0);
      final block = blockHolding(number);
      final index = blocks[block].indexWhere((held) => held.number == number);
      return DraftPosition(block, index + 1);
    }

    /// The row numbered [number]. A change that names none cannot be read.
    _Row held(int number) => blocks
        .expand((rows) => rows)
        .firstWhere(
          (row) => row.number == number,
          orElse: () => throw LlmException(
            'The change named row $number, but the plan has $exerciseCount '
            'rows.',
          ),
        );

    for (final change in changes) {
      switch (change) {
        case AdjustRow(:final row, :final patch):
          final target = held(row);
          final next = _adjusted(
            target.exercise,
            patch,
            context: contextFor(target.exercise.name),
          );
          if (next == target.exercise) continue;
          target.exercise = next;
          touched.add(blocks[blockHolding(row)]);
        // Asked for a new focus, the coach writes out a longer session and
        // replaces rows past the last one: those are additions.
        case ReplaceRow(:final row, :final exercise) when row > exerciseCount:
          final name =
              converter.libraryEntryFor(exercise.name)?.name ?? exercise.name;
          final isAlreadyIn = blocks
              .expand((rows) => rows)
              .any(
                (held) =>
                    !held.isRemoved &&
                    LlmTemplateConverter.isSameName(name, held.exercise.name),
              );
          if (isAlreadyIn || isLeftOut(exercise)) continue;
          blocks.last.add(
            _Row(
              -1,
              _newExercise(
                exercise,
                like: null,
                context: contextFor(exercise.name),
                converter: converter,
              ),
              null,
            ),
          );
          touched.add(blocks.last);
        case ReplaceRow(:final row, :final exercise):
          final target = held(row);
          final name =
              converter.libraryEntryFor(exercise.name)?.name ?? exercise.name;
          if (LlmTemplateConverter.isSameName(name, target.exercise.name)) {
            // The coach restates a row it means to keep, or only gives it new
            // numbers.
            final next = _adjusted(
              target.exercise,
              ExercisePatch.restating(exercise, target.exercise),
              context: contextFor(name),
            );
            if (next == target.exercise) continue;
            target.exercise = next;
            touched.add(blocks[blockHolding(row)]);
            continue;
          }
          if (isLeftOut(exercise)) continue;
          target.exercise = _newExercise(
            exercise,
            like: target.exercise,
            context: contextFor(exercise.name),
            converter: converter,
          );
          touched.add(blocks[blockHolding(row)]);
        case RemoveRow(:final row):
          final target = held(row);
          target.isRemoved = true;
          removedNames.add(target.exercise.name);
          touched.add(blocks[blockHolding(row)]);
        case AddRow(:final afterRow, :final exercise, :final newBlock):
          // The coach counts on past the draft's rows to follow what it added.
          final followed = afterRow > exerciseCount
              ? lastAdded
              : addedAfter[afterRow];
          if (followed == null && afterRow != 0 && afterRow <= exerciseCount) {
            held(afterRow);
          }
          if (isLeftOut(exercise)) continue;
          final added = _Row(
            -1,
            _newExercise(
              exercise,
              like: null,
              context: contextFor(exercise.name),
              converter: converter,
            ),
            null,
          );
          final DraftPosition place;
          if (followed != null) {
            final block = blocks.indexWhere((rows) => rows.contains(followed));
            place = DraftPosition(block, blocks[block].indexOf(followed) + 1);
          } else if (afterRow > exerciseCount) {
            place = DraftPosition(blocks.length - 1, blocks.last.length);
          } else {
            place = after(afterRow);
          }
          if (newBlock == null) {
            blocks[place.block].insert(place.exercise, added);
            touched.add(blocks[place.block]);
          } else {
            final made = rowsOfNewBlock(
              newBlock,
              preceding: afterRow == 0 && followed == null
                  ? null
                  : blocks[place.block],
              type: WorkoutBlockType.strength,
            )..add(added);
            touched.add(made);
          }
          addedAfter[afterRow] = added;
          lastAdded = added;
        case MoveRow(:final row, :final afterRow, :final newBlock):
          final target = held(row);
          if (afterRow != 0) held(afterRow);
          if (row == afterRow && newBlock == null) continue;
          final from = blocks[blockHolding(row)];
          final List<_Row> into;
          if (newBlock == null) {
            from.remove(target);
            final place = after(afterRow);
            into = blocks[place.block]..insert(place.exercise, target);
          } else {
            into = rowsOfNewBlock(
              newBlock,
              preceding: afterRow == 0 ? null : blocks[blockHolding(afterRow)],
              type: bases[blockHolding(row)].type,
            );
            from.remove(target);
            into.add(target);
          }
          target.moved = true;
          touched.addAll([from, into]);
        case RepeatBlock(:final row, rounds: final times):
          held(row);
          final block = blockHolding(row);
          if (times < 1 || times == rounds[block]) continue;
          rounds[block] = times;
          touched.add(blocks[block]);
        case RenameBlock(:final row, :final title):
          if (row > exerciseCount) continue;
          held(row);
          titles[blockHolding(row)] = title;
        case DescribeSession(:final title, :final reason):
          newName = title ?? newName;
          newReason = reason ?? newReason;
      }
    }

    final isRenamed =
        newName != template.name ||
        bases.indexed.any((entry) => entry.$2.title != titles[entry.$1]);
    if (touched.isEmpty && !isRenamed) {
      throw LlmException(['The change altered nothing', ...leftOut].join('; '));
    }
    // Removed rows stayed until now: later changes may be placed by them.
    for (final rows in blocks) {
      rows.removeWhere((held) => held.isRemoved);
    }
    if (blocks.every((rows) => rows.isEmpty)) {
      throw LlmException('The change would leave nothing to do.');
    }

    final marks = <DraftPosition, DraftMark>{};
    final positionsByFormerRow = <int, DraftPosition>{};
    var blockIndex = 0;
    for (final (source, rows) in blocks.indexed) {
      if (rows.isEmpty) continue;
      final isRepeatedDifferently = rounds[source] != bases[source].rounds;
      for (final (index, held) in rows.indexed) {
        final position = DraftPosition(blockIndex, index);
        if (held.original != null) {
          positionsByFormerRow[held.number] = position;
        }
        final mark = held.original == null
            ? DraftMark.added
            : isRepeatedDifferently ||
                  held.moved ||
                  held.exercise != held.original
            ? DraftMark.changed
            : null;
        if (mark != null) marks[position] = mark;
      }
      blockIndex++;
    }
    return _rebuilt(
      [
        for (final rows in blocks) [for (final held in rows) held.exercise],
      ],
      touched: {
        for (final (index, rows) in blocks.indexed)
          if (touched.contains(rows)) index,
      },
      bases: bases,
      rounds: rounds,
      titles: titles,
      name: newName,
      marks: marks,
      removed: removedNames,
      reason: newReason,
      positionsByFormerRow: positionsByFormerRow,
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

  /// [current] with [patch] applied. Loads it changes are held to the limits of
  /// a proposed one; what was already in the draft was accepted.
  WorkoutExercise _adjusted(
    WorkoutExercise current,
    ExercisePatch patch, {
    required WorkoutContext context,
  }) {
    final WorkoutExercise next;
    try {
      next = patch.appliedTo(current);
    } on FormatException catch (error) {
      throw LlmException(error.message);
    }
    if (identical(next, current)) return current;
    final before = current.plannedSets;

    PlannedSet limited(int index, PlannedSet set) {
      final held = before.isEmpty
          ? 0.0
          : before[index < before.length ? index : before.length - 1]
                    .weight
                    ?.kilograms ??
                0;
      if (((set.weight?.kilograms ?? 0) - held).abs() < 0.05) return set;
      final sets = context
          .withLimitedLoads(
            LlmExercise(
              name: current.name,
              prescription: '',
              trainingKind: current.trainingKind,
              plannedSets: [set],
            ),
          )
          .plannedSets;
      return sets.isEmpty ? set : sets.single;
    }

    return next.copyWith(
      plannedSets: [
        for (final (index, set) in next.plannedSets.indexed)
          limited(index, set),
      ],
    );
  }

  /// An exercise the coach brings in: its loads limited, and whatever sets and
  /// rest it leaves out taken from the row it replaces.
  WorkoutExercise _newExercise(
    LlmExercise proposed, {
    required WorkoutExercise? like,
    required WorkoutContext context,
    required LlmTemplateConverter converter,
  }) {
    final rest = proposed.restSeconds == null
        ? null
        : Duration(seconds: proposed.restSeconds!);
    var brought = proposed;
    if (brought.plannedSets.isEmpty && like != null) {
      final load = context.startingLoadFor(proposed);
      brought = brought.copyWith(
        prescription: '${like.plannedSets.length} sets',
        plannedSets: [
          for (final set in like.plannedSets)
            set.copyWith(weight: set.isWarmup ? null : load),
        ],
      );
    }
    if (brought.plannedSets.isEmpty) {
      final prescribed = _prescribed(
        converter.exercise(brought),
        like: like,
        load: context.startingLoadFor(brought),
      );
      return prescribed.copyWith(restDuration: rest ?? prescribed.restDuration);
    }
    final exercise = converter.exercise(context.withLimitedLoads(brought));
    return exercise.copyWith(
      restDuration: rest ?? like?.restDuration ?? exercise.restDuration,
    );
  }

  /// [picked] with working sets like those of [like], in the measure [picked]
  /// is done in. Without [like], its own sets, or two easy ones. A null [load]
  /// keeps the weight of its own sets.
  WorkoutExercise _prescribed(
    WorkoutExercise picked, {
    required WorkoutExercise? like,
    required Weight? load,
  }) {
    if (like == null) {
      final planned = picked.plannedSets.isEmpty
          ? picked.withFirstSets()
          : picked;
      return planned.copyWith(
        plannedSets: [
          for (final set in planned.plannedSets)
            set.isWarmup || load == null ? set : set.copyWith(weight: load),
        ],
      );
    }
    final numbers = ExerciseNumbers.of(like);
    final isTimed =
        picked.setMetricsStyle == ExerciseSetMetricsStyle.durationOnly;
    return picked.copyWith(
      plannedSets: List.filled(
        numbers.sets,
        PlannedSet(
          reps: isTimed ? null : numbers.reps ?? 8,
          duration: isTimed ? Duration(seconds: numbers.seconds ?? 30) : null,
          weight: load,
        ),
      ),
      targetSets: numbers.sets,
      restDuration: like.restDuration ?? const Duration(seconds: 60),
      prescription: '${numbers.sets} sets',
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

    /// The blocks [lists] fill, when they are not the draft's own.
    List<WorkoutBlock>? bases,
    List<int>? rounds,
    List<String>? titles,
    String? name,
    Map<DraftPosition, DraftMark> marks = const {},
    List<String> removed = const [],
    String? reason,
    Map<int, DraftPosition>? positionsByFormerRow,
  }) {
    final blocks = <WorkoutBlock>[];
    for (final (index, before) in (bases ?? template.blocks).indexed) {
      if (lists[index].isEmpty) continue;
      final block = before.copyWith(title: titles?[index] ?? before.title);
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
      template.copyWith(name: name ?? template.name, blocks: blocks),
      marks: marks,
      removed: removed,
      reason: reason,
      positionsByFormerRow: positionsByFormerRow,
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
        seconds +=
            work * exercise.sidedness.sidesWorkedPerSet +
            rest * exercise.sidedness.logsPerSet;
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
