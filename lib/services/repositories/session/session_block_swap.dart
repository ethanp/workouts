import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/session_rounds.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

/// Puts a new plan in place of one block of an open session, all or nothing.
///
/// The block's rows are changed in place rather than deleted and made again:
/// the server allows one block per position in a session, and uploads arrive
/// new rows first.
class SessionBlockSwap(final SqliteConnection _powerSync) {
  static const _uuid = Uuid();

  /// Every round of the block changes together. A logged set is recorded work,
  /// so it always stays: its exercise takes its plan from [plan] when that has
  /// it, and otherwise stays first in the block with only the sets done.
  ///
  /// Library exercises named in [plan] are reused as stored, and new ones are
  /// added. Throws [ArgumentError], changing nothing, when an exercise is in
  /// [plan] twice, a round that would go has logged sets, or rounds would be
  /// added ahead of a later block.
  Future<void> replace({
    required Session session,
    required String blockId,
    required WorkoutBlock plan,
  }) async {
    final roundBlocks = session.roundsAround(blockId);
    _requireRoundsFit(session, roundBlocks, plan);
    await _powerSync.writeTransaction((transaction) async {
      final now = clock.now().toUtc().toIso8601String();
      final planned = [
        for (final exercise in plan.exercises)
          exercise.copyWith(
            id: await LibraryExerciseStore.saveInTransaction(
              transaction,
              exercise,
              now: now,
              preserveExisting: true,
            ),
          ),
      ];
      if (planned.map((exercise) => exercise.id).toSet().length !=
          planned.length) {
        throw ArgumentError('An exercise can be in a session block only once');
      }
      for (var round = 0; round < plan.rounds; round++) {
        final roundBlock = roundBlocks.elementAtOrNull(round);
        final roundBlockId = roundBlock?.id ?? _uuid.v4();
        final totalRounds = plan.rounds == 1 ? null : plan.rounds;
        final roundIndex = totalRounds == null ? null : round + 1;
        await transaction.upsert(
          'session_blocks',
          {
            'id': roundBlockId,
            'type': plan.type.name,
            'target_duration_seconds': plan.targetDuration.inSeconds,
            'round_index': roundIndex,
            'total_rounds': totalRounds,
          },
          onlyWhenNew: {
            'session_id': session.id,
            'block_index': roundBlocks.first.blockIndex + round,
          },
        );
        await _writeExercises(transaction, roundBlockId, [
          if (roundBlock != null) ..._doneOutsidePlan(roundBlock, planned),
          ...planned,
        ]);
      }
      for (final surplusRound in roundBlocks.skip(plan.rounds)) {
        await _writeExercises(transaction, surplusRound.id, const []);
        await transaction.execute('DELETE FROM session_blocks WHERE id = ?', [
          surplusRound.id,
        ]);
      }
      await transaction.execute(
        'UPDATE sessions SET updated_at = ? WHERE id = ?',
        [now, session.id],
      );
    });
  }

  void _requireRoundsFit(
    Session session,
    List<SessionBlock> roundBlocks,
    WorkoutBlock plan,
  ) {
    for (final surplusRound in roundBlocks.skip(plan.rounds)) {
      if (surplusRound.logs.isNotEmpty) {
        throw ArgumentError(
          '${surplusRound.roundLabel} has logged sets, so the block needs at '
          'least ${surplusRound.roundIndex} rounds',
        );
      }
    }
    if (plan.rounds > roundBlocks.length &&
        roundBlocks.last.id != session.blocks.last.id) {
      throw ArgumentError(
        'A later block follows this one, so it can have at most '
        '${roundBlocks.length} rounds. Give each exercise more sets instead.',
      );
    }
  }

  List<WorkoutExercise> _doneOutsidePlan(
    SessionBlock block,
    List<WorkoutExercise> planned,
  ) {
    final plannedIds = planned.map((exercise) => exercise.id).toSet();
    return [
      for (final exercise in block.exercises)
        if (!plannedIds.contains(exercise.id))
          if (block.logs.where((log) => log.exerciseId == exercise.id).length
              case final loggedSets when loggedSets > 0)
            exercise.copyWith(
              plannedSets: exercise.plannedSets
                  .take((loggedSets / exercise.sidedness.logsPerSet).ceil())
                  .toList(),
            ),
    ];
  }

  /// Makes [exercises] the whole content of the block, in that order. An
  /// exercise already there keeps its row.
  Future<void> _writeExercises(
    SqliteWriteContext transaction,
    String blockId,
    List<WorkoutExercise> exercises,
  ) async {
    final rowIdByExercise = {
      for (final row in await transaction.getAll(
        'SELECT id, exercise_id FROM session_block_exercises '
        'WHERE block_id = ?',
        [blockId],
      ))
        row['exercise_id'] as String: row['id'] as String,
    };
    for (final (index, exercise) in exercises.indexed) {
      await transaction.upsert(
        'session_block_exercises',
        {
          'id': rowIdByExercise.remove(exercise.id) ?? _uuid.v4(),
          'exercise_index': index,
          'prescription': exercise.prescription,
          'planned_sets': PlannedSet.listToJsonString(exercise.plannedSets),
          'setup_duration_seconds': exercise.setupDuration?.inSeconds,
          'work_duration_seconds': exercise.workDuration?.inSeconds,
          'rest_duration_seconds': exercise.restDuration?.inSeconds,
        },
        onlyWhenNew: {'block_id': blockId, 'exercise_id': exercise.id},
      );
    }
    for (final removedRowId in rowIdByExercise.values) {
      await transaction.execute(
        'DELETE FROM session_block_exercises WHERE id = ?',
        [removedRowId],
      );
    }
  }
}
