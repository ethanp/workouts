import 'package:powersync/sqlite_async.dart';
import 'package:workouts/models/workout_block.dart';

class TemplateBlockStore(final SqliteWriteContext _transaction) {
  Future<void> insertBlock(
    String templateId,
    String blockId,
    int blockIndex,
    WorkoutBlock block,
  ) async {
    await _transaction.execute(
      '''
      INSERT INTO workout_blocks (
        id, template_id, block_index, type, title,
        target_duration_seconds, description, rounds
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      [
        blockId,
        templateId,
        blockIndex,
        block.type.name,
        block.title,
        block.targetDuration.inSeconds,
        block.description,
        block.rounds,
      ],
    );
  }
}
