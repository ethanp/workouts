import 'dart:async';
import 'dart:io';

import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/workout_generation/chosen_place_store.dart';
import 'package:workouts/features/goals/background_notes_provider.dart';
import 'package:workouts/features/library/influences_provider.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/templates/llm_template_converter.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

part 'workout_generation_provider.g.dart';

const _log = ELogger('SessionBuild');

sealed class const SessionBuild();

class const SessionBuildIdle() extends SessionBuild;

class const SessionBuilding(final SessionRequest request) extends SessionBuild;

/// [message] is one plain line; [request] keeps what was typed.
class const SessionBuildFailed(
  final SessionRequest request,
  final String message,
) extends SessionBuild;

/// Turns a typed request into today's workout. Kept alive so that leaving the
/// screen does not abandon a build.
@Riverpod(keepAlive: true)
class SessionBuildNotifier() extends _$SessionBuildNotifier {
  http.Client? _activeClient;

  @override
  SessionBuild build() => const SessionBuildIdle();

  /// Does nothing for a blank request. Nothing is stored unless the whole
  /// session arrives and this build has not been cancelled.
  Future<void> submit(SessionRequest request) async {
    if (request.isBlank) return;
    _activeClient?.close();
    final client = http.Client();
    _activeClient = client;
    state = SessionBuilding(request);

    try {
      final context = await ref.gatherWorkoutContext(request);
      if (!identical(_activeClient, client)) return;
      final proposed = await ref
          .read(llmServiceProvider)
          .buildSession(context: context, httpClient: client);
      if (!identical(_activeClient, client)) return;
      await _makeTodaysWorkout(context, proposed);
      await const ChosenPlaceStore().remember(request);
      if (identical(_activeClient, client)) state = const SessionBuildIdle();
    } catch (error, stackTrace) {
      // Cancelling closes the client, which surfaces here as an error.
      if (!identical(_activeClient, client)) return;
      _log.error(
        'Session building failed for "${request.words}": $error',
        null,
        stackTrace,
      );
      error.offerReport('Coach session', stackTrace);
      state = SessionBuildFailed(
        request,
        error.asPlainLine('The coach could not put a session together.'),
      );
    }
  }

  /// A picked saved workout is chosen as it is; anything else is built.
  Future<void> _makeTodaysWorkout(
    WorkoutContext context,
    LlmWorkoutSession proposed,
  ) async {
    final templateRepository = ref.read(templateRepositoryPowerSyncProvider);
    final saved = context.savedWorkoutPickedBy(proposed);
    if (saved != null) {
      await templateRepository.chooseTodaysWorkout(
        saved.id,
        request: context.request.words,
        reason: context.reasonForSavedWorkout(proposed),
      );
      return;
    }
    final session = context.withinLimits(proposed);
    await templateRepository.createTodaysWorkout(
      template: LlmTemplateConverter(context.library).fromSession(session),
      request: context.request.words,
      reason: session.reason,
    );
  }

  void cancel() {
    _activeClient?.close();
    _activeClient = null;
    state = const SessionBuildIdle();
  }
}

/// What the coach is told about the person before it answers [words]: places,
/// loads, health log, cardio, sessions, goals, influences and the library.
@riverpod
Future<String> coachBriefing(Ref ref, String words) async {
  final context = await ref.gatherWorkoutContext(SessionRequest(words: words));
  final client = http.Client();
  try {
    return await ref
        .read(llmServiceProvider)
        .briefingFor(context: context, httpClient: client);
  } finally {
    client.close();
  }
}

/// What a request is answered from.
extension GatheredWorkoutContext on Ref {
  Future<WorkoutContext> gatherWorkoutContext(SessionRequest request) async {
    final history = await _loaded(trainingHistoryProvider.future);
    final notes = await _loaded(backgroundNotesStreamProvider.future);
    final templateRepository = read(templateRepositoryPowerSyncProvider);
    return WorkoutContext(
      request: request,
      history: history,
      runPlan: await _loaded(runPlanProvider.future),
      backgroundNotes: notes.whereL((note) => note.isActive),
      influences: await _loaded(activeInfluencesProvider.future),
      locations: await _loaded(locationsProvider.future),
      library: await templateRepository.fetchExercises(),
      templates: await templateRepository.fetchTemplates(),
    );
  }

  /// Holds the provider open until it has a value, so that one nothing else
  /// is watching is not disposed while still loading.
  Future<T> _loaded<T>(ProviderListenable<Future<T>> provider) async {
    final subscription = listen(provider, (_, _) {});
    try {
      return await subscription.read();
    } finally {
      subscription.close();
    }
  }
}

/// A failed request to the coach, in one plain line.
extension PlainFailureLine on Object {
  String asPlainLine(String coachFailure) => switch (this) {
    LlmRateLimitedException() || LlmUnreachableException() => toString(),
    LlmException() => coachFailure,
    SocketException() ||
    http.ClientException() ||
    TimeoutException() => 'Could not reach the server. You may be offline.',
    _ => 'Something went wrong. Try again.',
  };

  /// Puts up the Email to me / Copy toast, whose report carries the log, for a
  /// failure whose line does not explain itself: not a connection or a limit.
  void offerReport(String operation, StackTrace stackTrace) {
    final bool explainsItself =
        this is LlmRateLimitedException ||
        this is LlmUnreachableException ||
        this is SocketException ||
        this is http.ClientException ||
        this is TimeoutException;
    if (!explainsItself) errorBus.add(AppError(operation, this, stackTrace));
  }
}
