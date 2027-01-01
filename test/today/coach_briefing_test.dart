import 'dart:convert';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/sqlite_async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/agent_api/agent_api_planning_context_routes.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

class _NoSymptoms() extends Fake implements SymptomLogReader {
  @override
  Future<HealthLog> read(Object httpClient, {DateTime? now}) async =>
      const HealthLog.empty();
}

/// Any use of the coach fails the test.
class _CoachNotToBeAsked() extends Fake implements LlmProxy;

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late Router router;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('briefing_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    final container = ProviderContainer(
      overrides: [
        trainingHistoryProvider.overrideWith(
          (ref) async => TrainingHistory(
            sessions: const [],
            goals: const [
              FitnessGoal(
                id: 'later',
                title: 'Made-up carry goal',
                category: GoalCategory.strength,
                priority: 3,
              ),
              FitnessGoal(
                id: 'first',
                title: 'Made-up balance goal',
                category: GoalCategory.balance,
              ),
            ],
            now: DateTime(2026, 6, 1, 12),
          ),
        ),
        backgroundNotesStreamProvider.overrideWith(
          (ref) => Stream.value(const [
            BackgroundNote(
              id: 'avoid',
              content: 'No made-up handstands',
              category: NoteCategory.avoid,
            ),
            BackgroundNote(
              id: 'old',
              content: 'An archived note',
              category: NoteCategory.avoid,
              isActive: false,
            ),
          ]),
        ),
        activeInfluencesProvider.overrideWith(
          (ref) => Stream.value(const [
            TrainingInfluence(
              id: 'influence',
              name: 'Made-up Coach',
              description: 'Patient.',
              principles: ['Leave reps in the tank'],
            ),
          ]),
        ),
        locationsProvider.overrideWith(
          (ref) => Stream.value(const [
            TrainingLocation(id: 'home', name: 'Home', equipment: 'mat'),
            TrainingLocation(id: 'gym', name: 'City Gym', equipment: 'barbell'),
          ]),
        ),
        templateRepositoryPowerSyncProvider.overrideWithValue(
          TemplateRepositoryPowerSync(database, waitForFirstSync: () async {}),
        ),
        runPlanProvider.overrideWith(
          (ref) async => const RunAnotherDay(reason: 'Made-up run reason.'),
        ),
        llmServiceProvider.overrideWithValue(
          LlmService(
            llmProxy: _CoachNotToBeAsked(),
            symptomLogReader: _NoSymptoms(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    router = Router();
    AgentApiPlanningContextRoutes(container: container).mount(router);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<String> contextFor(String words) async {
    final Response response = await router.call(
      Request(
        'POST',
        Uri.parse('http://localhost/planning-context'),
        body: jsonEncode({'request': words}),
      ),
    );
    final reply =
        jsonDecode(await response.readAsString()) as Map<String, dynamic>;
    return reply['context'] as String;
  }

  test('an agent reads goals, limits, places and influences', () async {
    final context = await contextFor('Something for today');
    expect(context, contains('Something for today'));
    expect(context, contains('No made-up handstands'));
    expect(context, isNot(contains('An archived note')));
    expect(context, contains('Leave reps in the tank'));
    expect(context, contains('City Gym'));
    expect(context, contains('No run today. Made-up run reason.'));
    expect(context, contains('Home'));
  });

  test('goals come highest priority first, with their priority', () async {
    final context = await contextFor('Something for today');
    final first = context.indexOf('Made-up balance goal (priority 1)');
    final later = context.indexOf('Made-up carry goal (priority 3)');
    expect(first, isNonNegative);
    expect(later, greaterThan(first));
    expect(context.indexOf('## Most due'), greaterThan(later));
  });

  test('a place named in the request leaves the others out', () async {
    expect(await contextFor('Train at home'), isNot(contains('City Gym')));
  });

  test('a call without a request is refused', () async {
    await expectLater(
      () async => router.call(
        Request(
          'POST',
          Uri.parse('http://localhost/planning-context'),
          body: '{}',
        ),
      ),
      throwsArgumentError,
    );
  });
}
