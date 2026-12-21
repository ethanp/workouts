import 'package:ethan_utils/ethan_utils.dart';
import 'package:powersync/powersync.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/exercise_benefit.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/warmup_sets.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:workouts/services/repositories/seed_templates.dart' as seeds;
import 'package:workouts/services/repositories/templates/llm_template_converter.dart';
import 'package:workouts/services/repositories/templates/stored_template_row_ids.dart';
import 'package:workouts/services/repositories/templates/template_block_store.dart';
import 'package:workouts/services/repositories/templates/template_exercise_store.dart';
import 'package:workouts/services/repositories/templates/template_hydrator.dart';

part 'template_repository_powersync.g.dart';

const _log = ELogger('TemplateRepo');
const _uuid = Uuid();

class TemplateRepositoryPowerSync(final PowerSyncDatabase _powerSync) {
  this {
    _hydrator = TemplateHydrator(_powerSync);
    _exerciseStore = TemplateExerciseStore(_powerSync);
  }

  late final TemplateHydrator _hydrator;
  late final TemplateExerciseStore _exerciseStore;
  Future<List<WorkoutTemplate>>? _seedRefresh;

  Future<List<String>> fetchExerciseNames() => _hydrator.fetchExerciseNames();

  Future<List<WorkoutExercise>> fetchExercises() => _hydrator.fetchExercises();

  Future<List<WorkoutTemplate>> fetchTemplates() async {
    await _exerciseStore.cleanOrphanedBlockExercises();

    final templateRows = await _powerSync.getAll(
      'SELECT * FROM workout_templates ORDER BY created_at DESC',
    );
    if (templateRows.isEmpty) return _runSeedRefresh(_reseedTemplates);
    if (await _needsSeedReset()) {
      _log.log('Seed templates are stale; resetting workout data.');
      return _runSeedRefresh(reseedTemplates);
    }
    final templates = await _hydrator.hydrateTemplates(templateRows);
    return templates;
  }

  Stream<List<WorkoutTemplate>> watchTemplates() {
    return _powerSync
        .watch(
          'SELECT * FROM workout_templates ORDER BY created_at DESC',
          triggerOnTables: const {'workout_templates', 'exercises'},
        )
        .asyncMap((templateRows) async {
          if (templateRows.isEmpty) return _runSeedRefresh(_reseedTemplates);
          if (await _needsSeedReset()) {
            _log.log('Seed templates are stale; resetting workout data.');
            return _runSeedRefresh(reseedTemplates);
          }
          final templates = await _hydrator.hydrateTemplates(templateRows);
          _log.log('${templates.length} workout template(s) in DB');
          return templates;
        });
  }

  /// Upserts [template] and replaces its blocks. A library exercise that
  /// already exists by name keeps its stored cues, benefits and equipment when
  /// [keepLibraryExercises] is true; otherwise the template's version wins.
  Future<void> saveTemplate(
    WorkoutTemplate template, {
    bool keepLibraryExercises = false,
  }) => _powerSync.writeTransaction((transaction) async {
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
      template.id,
    ];
    if (existing == null) {
      await transaction.execute('''
        INSERT INTO workout_templates (name, goal, notes, created_at, updated_at, id)
        VALUES (?, ?, ?, ?, ?, ?)
        ''', values);
    } else {
      await transaction.execute('''
        UPDATE workout_templates SET name = ?, goal = ?, notes = ?,
          created_at = ?, updated_at = ? WHERE id = ?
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
  });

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
        'SELECT template_id, day FROM todays_workout WHERE id = ?',
        parameters: [TodayWorkoutReference.rowId],
      )
      .map(
        (rows) =>
            rows.isEmpty ? null : TodayWorkoutReference.fromRow(rows.first),
      );

  Future<TodayWorkoutReference?> fetchTodaysWorkout() async {
    final row = await _powerSync.getOptional(
      'SELECT template_id, day FROM todays_workout WHERE id = ?',
      [TodayWorkoutReference.rowId],
    );
    return row == null ? null : TodayWorkoutReference.fromRow(row);
  }

  /// Makes [templateId] today's workout, replacing any earlier choice.
  Future<void> chooseTodaysWorkout(String templateId) async {
    final reference = TodayWorkoutReference.forToday(templateId);
    await _powerSync.upsert('todays_workout', {
      'id': TodayWorkoutReference.rowId,
      'template_id': reference.templateId,
      'day': reference.dayKey,
    });
  }

  Future<void> clearTodaysWorkout() => _powerSync.execute(
    'DELETE FROM todays_workout WHERE id = ?',
    [TodayWorkoutReference.rowId],
  );

  Future<WorkoutTemplate> createFromLlmOption(LlmWorkoutOption option) async {
    final template = LlmTemplateConverter.fromOption(option);
    await saveTemplate(template);
    return template;
  }

  Future<List<WorkoutTemplate>> reseedTemplates() async {
    _log.log(
      'reseedTemplates: wiping workout sessions, templates, and exercises',
    );
    await _powerSync.writeTransaction((transaction) async {
      await transaction.execute('DELETE FROM session_set_logs');
      await transaction.execute('DELETE FROM session_notes');
      await transaction.execute('DELETE FROM heart_rate_samples');
      await transaction.execute('DELETE FROM session_computed_metrics');
      await transaction.execute('DELETE FROM session_block_exercises');
      await transaction.execute('DELETE FROM session_blocks');
      await transaction.execute('DELETE FROM sessions');
      await transaction.execute('DELETE FROM workout_block_exercises');
      await transaction.execute('DELETE FROM workout_blocks');
      await transaction.execute('DELETE FROM workout_templates');
      await transaction.execute('DELETE FROM exercises');
    });
    return _reseedTemplates();
  }

  Future<void> updateExerciseBenefits(
    String exerciseId,
    List<ExerciseBenefit> benefits,
  ) => _exerciseStore.updateExerciseBenefits(exerciseId, benefits);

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

  Future<List<WorkoutTemplate>> _reseedTemplates() async {
    final templates = seeds.buildSeedTemplates();
    for (final template in templates) {
      await saveTemplate(template);
    }
    return templates;
  }

  Future<List<WorkoutTemplate>> _runSeedRefresh(
    Future<List<WorkoutTemplate>> Function() refresh,
  ) {
    final seedRefresh = _seedRefresh;
    if (seedRefresh != null) {
      return seedRefresh;
    }

    final nextSeedRefresh = refresh();
    _seedRefresh = nextSeedRefresh;
    return nextSeedRefresh.whenComplete(() {
      if (identical(_seedRefresh, nextSeedRefresh)) {
        _seedRefresh = null;
      }
    });
  }

  Future<bool> _needsSeedReset() async {
    final staleSeedTemplateRows = await _powerSync.getAll('''
      SELECT id
      FROM workout_templates
      WHERE id LIKE 'seed-template-%'
        AND id NOT IN (${_seedTemplatePlaceholders()})
      LIMIT 1
      ''', seeds.currentSeedTemplateIds.toList());
    if (staleSeedTemplateRows.isNotEmpty) return true;

    final staleSeedRows = await _powerSync.getAll('''
      SELECT wbe.id
      FROM workout_block_exercises wbe
      INNER JOIN workout_blocks wb ON wb.id = wbe.block_id
      INNER JOIN workout_templates wt ON wt.id = wb.template_id
      WHERE wt.id LIKE 'seed-template-%'
        AND (
          wbe.planned_sets IS NULL
          OR wbe.planned_sets = ''
          OR wbe.planned_sets = '[]'
          OR wbe.planned_sets NOT LIKE '%weightKg%'
        )
      LIMIT 1
    ''');
    return staleSeedRows.isNotEmpty;
  }

  String _seedTemplatePlaceholders() {
    return List.filled(seeds.currentSeedTemplateIds.length, '?').join(', ');
  }
}

@riverpod
TemplateRepositoryPowerSync templateRepositoryPowerSync(Ref ref) {
  final powerSyncDatabaseAsync = ref.watch(powerSyncDatabaseProvider);
  final powerSyncDatabase = powerSyncDatabaseAsync.value;
  if (powerSyncDatabase == null) {
    throw StateError('PowerSync database not initialized');
  }
  return TemplateRepositoryPowerSync(powerSyncDatabase);
}
