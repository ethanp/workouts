import 'package:powersync/sqlite_async.dart';

/// The ids a template's block and block-exercise rows are stored under,
/// read before a save replaces them.
///
/// Saving a template deletes its rows and writes them again. The sync
/// uploader sends inserts before deletes, so a rewritten row under a new id
/// collides on its unique key (template and block index; block, exercise and
/// position) with the old row that is still on the server. The uploader then
/// discards the new row as orphaned, and the delete that follows leaves the
/// template empty. Writing each row back under its stored id turns the
/// rewrite into an update of the same row.
class StoredTemplateRowIds({
  required final Map<int, String> blockIdByIndex,
  required final Map<String, String> blockExerciseIdByPosition,
}) {
  static Future<StoredTemplateRowIds> read(
    SqliteWriteContext transaction,
    String templateId,
  ) async {
    final blockRows = await transaction.getAll(
      'SELECT id, block_index FROM workout_blocks WHERE template_id = ?',
      [templateId],
    );
    final blockExerciseRows = await transaction.getAll(
      '''
      SELECT wbe.id, wbe.block_id, wbe.exercise_id, wbe.exercise_index
      FROM workout_block_exercises wbe
      INNER JOIN workout_blocks wb ON wb.id = wbe.block_id
      WHERE wb.template_id = ?
      ''',
      [templateId],
    );
    return StoredTemplateRowIds(
      blockIdByIndex: {
        for (final blockRow in blockRows)
          blockRow['block_index'] as int: blockRow['id'] as String,
      },
      blockExerciseIdByPosition: {
        for (final blockExerciseRow in blockExerciseRows)
          _position(
            blockId: blockExerciseRow['block_id'] as String,
            exerciseId: blockExerciseRow['exercise_id'] as String,
            exerciseIndex: blockExerciseRow['exercise_index'] as int,
          ): blockExerciseRow['id'] as String,
      },
    );
  }

  /// The stored id of the block at [blockIndex], or null when the template
  /// had no block there.
  String? blockIdAt(int blockIndex) => blockIdByIndex[blockIndex];

  /// The stored id of this exercise at this position in the block, or null
  /// when the block did not hold it there.
  String? blockExerciseIdAt({
    required String blockId,
    required String exerciseId,
    required int exerciseIndex,
  }) =>
      blockExerciseIdByPosition[_position(
        blockId: blockId,
        exerciseId: exerciseId,
        exerciseIndex: exerciseIndex,
      )];

  static String _position({
    required String blockId,
    required String exerciseId,
    required int exerciseIndex,
  }) => '$blockId|$exerciseId|$exerciseIndex';
}
