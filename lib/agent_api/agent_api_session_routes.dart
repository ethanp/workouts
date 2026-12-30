import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_template_spec.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

/// Reads the open session and changes what is still ahead in it. Nothing here
/// starts, finishes or logs a session, or removes a logged set.
class AgentApiSessionRoutes({required final ProviderContainer container}) {
  void mount(Router router) {
    router
      ..get('/session', _readOpenSession)
      ..put('/session/blocks/<blockId>', _replaceBlock);
  }

  Future<SessionRepositoryPowerSync> _openRepository() async {
    // The repository needs the database, which may still be opening.
    await container.read(powerSyncDatabaseProvider.future);
    return container.read(sessionRepositoryPowerSyncProvider);
  }

  Future<Response> _readOpenSession(Request request) async {
    final session = await (await _openRepository()).fetchOpenSession();
    return jsonOk({'session': session == null ? null : _encode(session)});
  }

  Future<Response> _replaceBlock(Request request, String blockId) async {
    final repository = await _openRepository();
    final session = await repository.fetchOpenSession();
    if (session == null) return jsonError('No session is open', status: 404);
    if (!session.blocks.any((block) => block.id == blockId)) {
      return jsonError(
        'The open session has no block with id $blockId',
        status: 404,
      );
    }
    final changed = await repository.replaceBlock(
      session,
      blockId,
      WorkoutTemplateSpec.decodeBlock(
        await request.readJsonObject(),
        blockId: blockId,
        path: 'block',
      ),
    );
    return jsonOk({'session': _encode(changed)});
  }

  Map<String, Object?> _encode(Session session) => {
    'id': session.id,
    'startedAt': session.startedAt.toLocal().toIso8601String(),
    'isPaused': session.isPaused,
    'blocks': [
      for (final (index, block) in session.blocks.indexed)
        {
          'id': block.id,
          'number': index + 1,
          'round': ?block.roundLabel,
          'type': block.type.name,
          'targetSeconds': block.targetDuration.inSeconds,
          'exercises': [
            for (final exercise in block.exercises)
              {
                ...WorkoutTemplateSpec.encodeExercise(exercise),
                'loggedSets': ExerciseSetPlanContext(
                  block: block,
                  exercise: exercise,
                ).loggedSetCount,
              },
          ],
        },
    ],
  };
}
