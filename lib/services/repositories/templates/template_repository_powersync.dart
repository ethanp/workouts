import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:workouts/services/repositories/seed_templates.dart' as seeds;
import 'package:workouts/services/repositories/templates/stored_template_row_ids.dart';
import 'package:workouts/services/repositories/templates/template_block_store.dart';
import 'package:workouts/services/repositories/templates/template_exercise_store.dart';
import 'package:workouts/services/repositories/templates/template_hydrator.dart';

part 'template_repository_powersync.g.dart';

const _log = ELogger('TemplateRepo');
const _uuid = Uuid();

class TemplateRepositoryPowerSync(
  final SqliteQueries _powerSync, {

  /// Completes once this device has downloaded the server's rows.
  required final Future<void> Function() _waitForFirstSync,
}) {
  this {
    _hydrator = TemplateHydrator(_powerSync);
    _exerciseStore = TemplateExerciseStore(_powerSync);
  }

  late final TemplateHydrator _hydrator;
  late final TemplateExerciseStore _exerciseStore;
  Future<void>? _seeding;

  Future<List<String>> fetchExerciseNames() => _hydrator.fetchExerciseNames();

  Future<List<WorkoutExercise>> fetchExercises() => _hydrator.fetchExercises();

  /// Every stored template, request-built ones included. Writes nothing.
  Future<List<WorkoutTemplate>> fetchTemplates() async =>
      _hydrator.hydrateTemplates(
        await _powerSync.getAll(
          'SELECT * FROM workout_templates ORDER BY created_at DESC',
        ),
      );

  /// Like [fetchTemplates], live. While there are no templates at all it also
  /// arranges for the starting library to be added once the first sync has
  /// shown the server has none either; seeding sooner would upload rows over
  /// the server's.
  Stream<List<WorkoutTemplate>> watchTemplates() {
    return _powerSync
        .watch(
          'SELECT * FROM workout_templates ORDER BY created_at DESC',
          triggerOnTables: const {'workout_templates', 'exercises'},
        )
        .asyncMap((templateRows) async {
          if (templateRows.isEmpty) {
            _seeding ??= _seedEmptyLibraryAfterFirstSync();
          }
          final templates = await _hydrator.hydrateTemplates(templateRows);
          _log.log('${templates.length} workout template(s) in DB');
          return templates;
        });
  }

  Future<void> _seedEmptyLibraryAfterFirstSync() async {
    try {
      await _waitForFirstSync();
      await _powerSync.writeTransaction((transaction) async {
        final anyTemplate = await transaction.getOptional(
          'SELECT id FROM workout_templates LIMIT 1',
        );
        if (anyTemplate != null) return;
        for (final template in seeds.buildSeedTemplates()) {
          await _saveInTransaction(
            transaction,
            template,
            keepLibraryExercises: true,
          );
        }
      });
    } catch (error) {
      _log.warn('Could not add the starting library: $error');
    } finally {
      _seeding = null;
    }
  }

  /// Upserts [template] and replaces its blocks. A library exercise that
  /// already exists by name keeps its stored cues and equipment when
  /// [keepLibraryExercises] is true; otherwise the template's version wins.
  /// A null [WorkoutTemplate.request] keeps the stored one, so editing a
  /// request-built template does not move it into the library.
  Future<void> saveTemplate(
    WorkoutTemplate template, {
    bool keepLibraryExercises = false,
  }) => _powerSync.writeTransaction(
    (transaction) => _saveInTransaction(
      transaction,
      template,
      keepLibraryExercises: keepLibraryExercises,
    ),
  );

  Future<void> _saveInTransaction(
    SqliteWriteContext transaction,
    WorkoutTemplate template, {
    required bool keepLibraryExercises,
  }) async {
    final existing = await transaction.getOptional(
      'SELECT id FROM workout_templates WHERE id = ?',
      [template.id],
    );
    final StoredTemplateRowIds storedRowIds = await StoredTemplateRowIds.read(
      transaction,
      template.id,
    );

    final String now = DateTime.now().toIso8601String();
    final List<Object?> values = [
      template.name,
      template.goal,
      template.notes ?? '',
      template.createdAt?.toIso8601String() ?? now,
      now,
      template.request,
      template.id,
    ];
    if (existing == null) {
      await transaction.execute('''
        INSERT INTO workout_templates
          (name, goal, notes, created_at, updated_at, request, id)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ''', values);
    } else {
      await transaction.execute('''
        UPDATE workout_templates SET name = ?, goal = ?, notes = ?,
          created_at = ?, updated_at = ?, request = COALESCE(?, request)
        WHERE id = ?
        ''', values);
      // PowerSync's local tables do not cascade, so the block exercises go
      // first or they outlive their blocks.
      await transaction.execute(
        '''
        DELETE FROM workout_block_exercises WHERE block_id IN (
          SELECT id FROM workout_blocks WHERE template_id = ?
        )
        ''',
        [template.id],
      );
      await transaction.execute(
        'DELETE FROM workout_blocks WHERE template_id = ?',
        [template.id],
      );
    }

    await _saveBlocks(
      transaction,
      template,
      now,
      storedRowIds: storedRowIds,
      preserveExistingExercises: keepLibraryExercises,
    );
  }

  Future<void> _saveBlocks(
    SqliteWriteContext transaction,
    WorkoutTemplate template,
    String now, {
    required StoredTemplateRowIds storedRowIds,
    required bool preserveExistingExercises,
  }) async {
    final blockStore = TemplateBlockStore(transaction);
    for (
      var blockIndex = 0;
      blockIndex < template.blocks.length;
      blockIndex++
    ) {
      final block = template.blocks[blockIndex];
      final blockId =
          storedRowIds.blockIdAt(blockIndex) ??
          (block.id.isEmpty ? _uuid.v4() : block.id);
      await blockStore.insertBlock(template.id, blockId, blockIndex, block);
      await _exerciseStore.insertBlockExercises(
        transaction,
        blockId,
        block.exercises,
        now,
        storedRowIds: storedRowIds,
        preserveExistingExercises: preserveExistingExercises,
      );
    }
  }

  Future<void> deleteTemplate(String templateId) async {
    _log.log('deleteTemplate: $templateId');
    await _powerSync.writeTransaction((transaction) async {
      // PowerSync's local tables do not cascade; the server's does, so the
      // other devices clear it themselves.
      await transaction.execute(
        'DELETE FROM todays_workout WHERE template_id = ?',
        [templateId],
      );
      await transaction.execute('DELETE FROM workout_templates WHERE id = ?', [
        templateId,
      ]);
    });
  }

  Stream<TodayWorkoutReference?> watchTodaysWorkout() => _powerSync
      .watch(
        'SELECT template_id, day, request, reason FROM todays_workout '
        'WHERE id = ?',
        parameters: [TodayWorkoutReference.rowId],
      )
      .map(
        (rows) =>
            rows.isEmpty ? null : TodayWorkoutReference.fromRow(rows.first),
      );

  Future<TodayWorkoutReference?> fetchTodaysWorkout() =>
      _readTodaysWorkout(_powerSync);

  Future<TodayWorkoutReference?> _readTodaysWorkout(
    SqliteReadContext database,
  ) async {
    final row = await database.getOptional(
      'SELECT template_id, day, request, reason FROM todays_workout '
      'WHERE id = ?',
      [TodayWorkoutReference.rowId],
    );
    return row == null ? null : TodayWorkoutReference.fromRow(row);
  }

  /// Saves a session built for [request] and makes it today's workout,
  /// returning it as stored. Library exercises it names keep their stored
  /// details. The request-built template it replaces as today's is deleted if
  /// no session was ever started from it.
  ///
  /// Throws [ArgumentError], writing nothing, for a blank [request] or when
  /// [template] has the id of a library template.
  Future<WorkoutTemplate> createTodaysWorkout({
    required WorkoutTemplate template,
    required String request,
    required String reason,
  }) async {
    final String requested = _requireRequest(request);
    final WorkoutTemplate built = template.copyWith(request: requested);
    await _powerSync.writeTransaction((transaction) async {
      final stored = await transaction.getOptional(
        'SELECT request FROM workout_templates WHERE id = ?',
        [template.id],
      );
      if (stored != null && stored['request'] == null) {
        throw ArgumentError(
          'A built session cannot overwrite a library template.',
        );
      }
      await _saveInTransaction(transaction, built, keepLibraryExercises: true);
      await _pointTodayAt(
        transaction,
        TodayWorkoutReference.forToday(
          template.id,
          request: requested,
          reason: reason,
        ),
      );
    });
    return built;
  }

  /// Saves an edit to today's request-built draft. Library exercises keep
  /// their stored details. Writes nothing and returns false when [draft] is no
  /// longer today's, is a library template, or has been started.
  Future<bool> saveTodaysDraft(
    WorkoutTemplate draft, {
    required String reason,
  }) => _powerSync.writeTransaction((transaction) async {
    final reference = await _readTodaysWorkout(transaction);
    final editable = await transaction.getOptional(
      '''
          SELECT id FROM workout_templates
          WHERE id = ? AND request IS NOT NULL
            AND NOT EXISTS (SELECT 1 FROM sessions WHERE template_id = ?)
          ''',
      [draft.id, draft.id],
    );
    if (reference?.templateId != draft.id || editable == null) return false;
    await _saveInTransaction(transaction, draft, keepLibraryExercises: true);
    await transaction.execute(
      'UPDATE todays_workout SET reason = ? WHERE id = ?',
      [reason, TodayWorkoutReference.rowId],
    );
    return true;
  });

  /// Makes the stored template [templateId] today's workout, replacing any
  /// earlier choice the same way [createTodaysWorkout] does.
  ///
  /// Throws [ArgumentError], writing nothing, for a blank [request] or an
  /// unknown template.
  Future<void> chooseTodaysWorkout(
    String templateId, {
    required String request,
    String reason = '',
  }) async {
    final String requested = _requireRequest(request);
    await _powerSync.writeTransaction((transaction) async {
      final stored = await transaction.getOptional(
        'SELECT id FROM workout_templates WHERE id = ?',
        [templateId],
      );
      if (stored == null) {
        throw ArgumentError('No template with id $templateId');
      }
      await _pointTodayAt(
        transaction,
        TodayWorkoutReference.forToday(
          templateId,
          request: requested,
          reason: reason,
        ),
      );
    });
  }

  static String _requireRequest(String request) {
    final String requested = request.trim();
    if (requested.isEmpty) {
      throw ArgumentError("Today's workout needs a request.");
    }
    return requested;
  }

  Future<void> _pointTodayAt(
    SqliteWriteContext transaction,
    TodayWorkoutReference reference,
  ) async {
    final TodayWorkoutReference? replaced = await _readTodaysWorkout(
      transaction,
    );
    await transaction.execute(
      replaced == null
          ? 'INSERT INTO todays_workout (template_id, day, request, reason, id) '
                'VALUES (?, ?, ?, ?, ?)'
          : 'UPDATE todays_workout SET template_id = ?, day = ?, request = ?, '
                'reason = ? WHERE id = ?',
      [
        reference.templateId,
        reference.dayKey,
        reference.request,
        reference.reason,
        TodayWorkoutReference.rowId,
      ],
    );
    if (replaced == null || !replaced.isForToday) return;
    if (replaced.templateId == reference.templateId) return;
    await _deleteIfNeverStarted(transaction, replaced.templateId);
  }

  /// Deletes a request-built template that no session refers to. Library
  /// templates are left alone.
  Future<void> _deleteIfNeverStarted(
    SqliteWriteContext transaction,
    String templateId,
  ) async {
    final unstarted = await transaction.getOptional(
      '''
      SELECT id FROM workout_templates
      WHERE id = ? AND request IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM sessions WHERE template_id = ?)
      ''',
      [templateId, templateId],
    );
    if (unstarted == null) return;
    await transaction.execute(
      '''
      DELETE FROM workout_block_exercises WHERE block_id IN (
        SELECT id FROM workout_blocks WHERE template_id = ?
      )
      ''',
      [templateId],
    );
    await transaction.execute(
      'DELETE FROM workout_blocks WHERE template_id = ?',
      [templateId],
    );
    await transaction.execute('DELETE FROM workout_templates WHERE id = ?', [
      templateId,
    ]);
  }

  Future<void> clearTodaysWorkout() => _powerSync.execute(
    'DELETE FROM todays_workout WHERE id = ?',
    [TodayWorkoutReference.rowId],
  );

  Future<void> addWarmupSet({
    required String templateId,
    required String blockId,
    required WorkoutExercise exercise,
  }) => _persistMutatedWarmupSets(
    templateId: templateId,
    blockId: blockId,
    exercise: exercise,
    mutate: (warmupSets) => warmupSets.withOneAdded(),
  );

  Future<void> removeWarmupSet({
    required String templateId,
    required String blockId,
    required WorkoutExercise exercise,
  }) => _persistMutatedWarmupSets(
    templateId: templateId,
    blockId: blockId,
    exercise: exercise,
    mutate: (warmupSets) => warmupSets.withOneRemoved(),
  );

  Future<void> _persistMutatedWarmupSets({
    required String templateId,
    required String blockId,
    required WorkoutExercise exercise,
    required List<PlannedSet> Function(WarmupSets) mutate,
  }) {
    final warmupSets = WarmupSets(
      plannedSets: exercise.plannedSets,
      exercise: exercise,
      loggedSetCount: 0,
    );
    return _exerciseStore.updatePlannedSets(
      templateId: templateId,
      blockId: blockId,
      exerciseId: exercise.id,
      plannedSets: mutate(warmupSets),
    );
  }
}

@riverpod
TemplateRepositoryPowerSync templateRepositoryPowerSync(Ref ref) {
  final powerSyncDatabaseAsync = ref.watch(powerSyncDatabaseProvider);
  final powerSyncDatabase = powerSyncDatabaseAsync.value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return TemplateRepositoryPowerSync(
    powerSyncDatabase,
    waitForFirstSync: powerSyncDatabase.waitForFirstSync,
  );
}
