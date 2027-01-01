import 'package:clock/clock.dart';

import 'dart:async';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/balance/quick_do_day.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/running/run_answer_store.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/chat_message.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/exercise_replacement_suggestion.dart';
import 'package:workouts/models/fitness_goal.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/draft_reply_reader.dart';
import 'package:workouts/providers/health_log_provider.dart';
import 'package:workouts/services/backend/service_urls.dart';
import 'package:workouts/models/quick_do.dart';
import 'package:workouts/services/llm/llm_quick_do_swap_prompt.dart';
import 'package:workouts/services/llm/llm_form_cue_prompt.dart';
import 'package:workouts/services/llm/llm_influence_prompt.dart';
import 'package:workouts/services/llm/llm_location_equipment_prompt.dart';
import 'package:workouts/services/llm/llm_replacement_prompt.dart';
import 'package:workouts/services/llm/llm_response_parser.dart';
import 'package:workouts/services/llm/llm_run_prompt.dart';
import 'package:workouts/services/llm/llm_workout_prompt.dart';

part 'llm_service.g.dart';

const _log = ELogger('LlmService');
const _workoutCompletionTokenLimit = 6000;

/// How long a streamed reply may go without another word.
const _longestSilence = Duration(seconds: 60);

/// How long Today goes without a run suggestion before the fixed rules give one.
const _longestRunAnswerWait = Duration(seconds: 20);

class LlmService({
  required final LlmProxy _llmProxy,
  required final SymptomLogReader _symptomLogReader,
}) {
  /// One session for [context]'s request. Closing [httpClient] abandons it.
  Future<LlmWorkoutSession> buildSession({
    required WorkoutContext context,
    required http.Client httpClient,
  }) async {
    _log.log('Building a session...');
    const prompt = LlmWorkoutPromptBuilder();
    final reply = await _llmProxy.askForJson(
      systemPrompt: prompt.buildSystemPrompt(),
      userPrompt: await briefingFor(context: context, httpClient: httpClient),
      httpClient: httpClient,
      maxCompletionTokens: _workoutCompletionTokenLimit,
    );
    return const LlmResponseParser().parseWorkoutResponse(reply);
  }

  /// Today's run as the coach judges it from [history] and the Health log. The
  /// coach is asked only when what it would be told has changed since its saved
  /// answer. When it does not answer, [RunPlan.byFixedRules].
  Future<RunPlan> planRun(
    TrainingHistory history, {
    required http.Client httpClient,
  }) async {
    if (RunPlan.hasRunToday(history)) {
      return const RunAnotherDay.afterTodaysRun();
    }
    final symptomLog = (await _symptomLogReader.read(
      httpClient,
      now: history.now,
    )).symptomsAsOf(history.now);
    final prompt = LlmRunPrompt(history: history, symptomLog: symptomLog);
    const answers = RunAnswerStore();
    try {
      if (await answers.replyTo(prompt.userPrompt) case final saved?) {
        return prompt.readReply(saved);
      }
      final reply = await _llmProxy
          .askForJson(
            systemPrompt: LlmRunPrompt.systemPrompt,
            userPrompt: prompt.userPrompt,
            httpClient: httpClient,
            maxCompletionTokens: 600,
          )
          .timeout(_longestRunAnswerWait);
      final plan = prompt.readReply(reply);
      await answers.save(prompt: prompt.userPrompt, reply: reply);
      return plan;
    } catch (error, stackTrace) {
      _log.warn('No run answer from the coach: $error');
      if (error is! LlmRequestException && error is! TimeoutException) {
        error.offerReport('Coach run answer', stackTrace);
      }
      return RunPlan.byFixedRules(history, symptomLog);
    }
  }

  /// Which of [quickDosToCome] should give way to a move that helps with what
  /// [symptomLines] say hurts.
  Future<List<QuickDoSwap>> suggestQuickDoSwaps({
    required List<String> symptomLines,
    required List<PlannedQuickDo> quickDosToCome,
  }) async {
    final prompt = LlmQuickDoSwapPrompt(
      symptomLines: symptomLines,
      quickDosToCome: quickDosToCome,
    );
    return prompt.readReply(
      await _llmProxy.askForJson(
        systemPrompt: LlmQuickDoSwapPrompt.systemPrompt,
        userPrompt: prompt.userPrompt,
      ),
    );
  }

  Future<SymptomLog> _symptomsNow(http.Client httpClient) async {
    final DateTime now = clock.now();
    return (await _symptomLogReader.read(
      httpClient,
      now: now,
    )).symptomsAsOf(now);
  }

  /// [context] and the recent health log as the coach reads them. Asks the
  /// coach nothing.
  Future<String> briefingFor({
    required WorkoutContext context,
    required http.Client httpClient,
  }) async => const LlmWorkoutPromptBuilder().buildUserPrompt(
    context,
    symptomLog: await _symptomsNow(httpClient),
  );

  /// The changes [context]'s words ask of [draft], given as they are written.
  /// The last reply is the complete one, or the stream fails. [rejection] says
  /// why the reply before this one could not be used. Closing [httpClient]
  /// abandons it.
  Stream<DraftReply> reviseSession({
    required WorkoutContext context,
    required WorkoutTemplate draft,
    required http.Client httpClient,
    String? rejection,
  }) async* {
    _log.log('Changing the draft...');
    const prompt = LlmWorkoutPromptBuilder();
    final reader = DraftReplyReader();
    final symptomLog = await _symptomsNow(httpClient);
    final pieces = _llmProxy.streamReply(
      messages: [
        {'role': 'system', 'content': prompt.buildRevisionSystemPrompt()},
        {
          'role': 'user',
          'content': prompt.buildRevisionPrompt(
            context,
            draft,
            symptomLog: symptomLog,
            rejection: rejection,
          ),
        },
      ],
      httpClient: httpClient,
      maxCompletionTokens: _workoutCompletionTokenLimit,
      repliesInJson: true,
    );
    await for (final piece in pieces.timeout(_longestSilence)) {
      if (reader.add(piece)) yield reader.soFar;
    }
    yield reader.complete();
  }

  Stream<String> streamChat({
    required String systemPrompt,
    required List<ChatMessage> history,
    required http.Client httpClient,
    int maxTokens = 800,
  }) {
    return _llmProxy.streamReply(
      messages: [
        {'role': 'system', 'content': systemPrompt},
        ...history.map((message) => message.toOpenAiJson()),
      ],
      httpClient: httpClient,
      maxCompletionTokens: maxTokens,
    );
  }

  Future<ExerciseCueEdit?> suggestFormCue({
    required WorkoutExercise exercise,
    required List<ChatMessage> conversation,
  }) async {
    final prompt = LlmFormCuePrompt(
      exercise: exercise,
      conversation: conversation,
    );
    final reply = await _llmProxy.askForJson(
      systemPrompt: LlmFormCuePrompt.systemPrompt,
      userPrompt: prompt.userPrompt,
      maxCompletionTokens: 400,
    );
    return const LlmResponseParser().parseFormCueResponse(reply);
  }

  Future<TrainingInfluence> generateInfluenceDetails({
    required String id,
    required String name,
    String? currentDescription,
    List<String>? currentPrinciples,
  }) async {
    final prompt = LlmInfluencePrompt.forName(
      name: name,
      currentDescription: currentDescription,
      currentPrinciples: currentPrinciples,
    );
    _log.log(
      prompt.isRevision
          ? 'Revising influence details for "$name"...'
          : 'Generating influence details for "$name"...',
    );
    final reply = await _llmProxy.askForJson(
      systemPrompt: prompt.systemPrompt,
      userPrompt: prompt.userPrompt,
    );
    return const LlmResponseParser().parseInfluenceResponse(
      reply,
      id: id,
      name: name,
    );
  }

  Future<String> generateLocationEquipment({
    required String locationName,
    String? currentEquipment,
  }) async {
    final prompt = LlmLocationEquipmentPrompt.forLocation(
      locationName: locationName,
      currentEquipment: currentEquipment,
    );
    _log.log(
      prompt.isRevision
          ? 'Revising equipment for "$locationName"...'
          : 'Generating equipment for "$locationName"...',
    );
    final reply = await _llmProxy.askForJson(
      systemPrompt: prompt.systemPrompt,
      userPrompt: prompt.userPrompt,
    );
    return const LlmResponseParser().parseLocationEquipmentResponse(reply);
  }

  Future<List<ExerciseReplacementSuggestion>> suggestExerciseReplacements({
    required WorkoutExercise originalExercise,
    String? availableEquipment,
    required List<FitnessGoal> activeGoals,
    required List<WorkoutExercise> libraryExercises,
    Set<String> excludeIds = const {},
  }) async {
    _log.log('Suggesting replacements for "${originalExercise.name}"...');
    final prompt = LlmReplacementPrompt.forExercise(
      originalExercise: originalExercise,
      availableEquipment: availableEquipment,
      activeGoals: activeGoals,
      libraryExercises: libraryExercises,
      excludeIds: excludeIds,
    );
    final reply = await _llmProxy.askForJson(
      systemPrompt: prompt.systemPrompt,
      userPrompt: prompt.userPrompt,
      // Eight new exercises with cues overrun the default, and a
      // truncated reply parses as no suggestions.
      maxCompletionTokens: 5000,
    );
    return const LlmResponseParser().parseReplacementSuggestionsResponse(
      reply,
      libraryById: {
        for (final exercise in libraryExercises) exercise.id: exercise,
      },
    );
  }
}

@riverpod
LlmService llmService(Ref ref) {
  final String proxyUrl = ref.watch(llmProxyUrlProvider);
  final llmProxy = LlmProxy.fromEnv(
    appName: 'workouts',
    resolveBaseUrl: () async => proxyUrl,
  );
  return LlmService(
    llmProxy: llmProxy,
    symptomLogReader: ref.watch(symptomLogReaderProvider),
  );
}
