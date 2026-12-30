import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';

/// What the app's own coach is told before it builds a session, so an agent
/// plans from the same goals, notes, equipment, loads and history.
class AgentApiPlanningContextRoutes({
  required final ProviderContainer container,
}) {
  void mount(Router router) => router.post('/planning-context', _read);

  /// Changes nothing. `request` is the person's own words: places and minutes
  /// named in them narrow what is offered, as they do for the coach.
  Future<Response> _read(Request request) async {
    final Map<String, dynamic> body = await request.readJsonObject();
    final briefing = coachBriefingProvider(body.requiredString('request'));
    // Held open until it has a value: nothing else watches it.
    final subscription = container.listen(briefing.future, (_, _) {});
    try {
      return jsonOk({'context': await subscription.read()});
    } finally {
      subscription.close();
    }
  }
}
