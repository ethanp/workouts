import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/services/repositories/goals_repository_powersync.dart';

/// The goals the training is for. Read-only: they are written in the app.
class AgentApiGoalRoutes({required final ProviderContainer container}) {
  void mount(Router router) => router.get('/goals', _listGoals);

  Future<Response> _listGoals(Request request) async {
    // The repository needs the database, which may still be opening.
    await container.read(powerSyncDatabaseProvider.future);
    final goals = await container
        .read(goalsRepositoryPowerSyncProvider)
        .fetchGoals();
    return jsonOk({
      'goals': [
        for (final goal in goals)
          {
            'title': goal.title,
            'priority': goal.priority,
            'category': goal.category.name,
            'status': goal.status.name,
            if (goal.description.isNotEmpty) 'description': goal.description,
            if (goal.targetDate != null)
              'targetDate': goal.targetDate!.toIso8601String(),
          },
      ],
    });
  }
}
