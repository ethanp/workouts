import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/llm/draft_reply_reader.dart';
import 'package:workouts/services/llm/llm_response_parser.dart';
import 'package:workouts/services/llm/llm_service.dart';

/// Stands in for the coach: records what it was sent and answers with [reply],
/// read by the real parser, or throws [failure].
class FakeCoach({var Map<String, Object?>? reply, var Object? failure})
    extends Fake
    implements LlmService {
  final List<WorkoutContext> received = [];

  /// What a change in words is answered with.
  List<Map<String, Object?>> edits = [];

  /// What it answers with once told its first reply could not be used; null
  /// repeats [edits].
  List<Map<String, Object?>>? editsOnceTold;

  /// Why each change was asked again; null for a first ask.
  final List<String?> rejections = [];

  /// While set, the reply to a change waits for it.
  Completer<void>? hold;

  /// While set, a reply to a change stops after its first edit until it ends.
  Completer<void>? holdAfterFirstEdit;

  /// The draft and context of each change asked for.
  final List<WorkoutTemplate> revisedDrafts = [];
  final List<WorkoutContext> revisions = [];

  /// A coach with nothing to add to the fixed run rules.
  @override
  Future<RunPlan> planRun(
    TrainingHistory history, {
    required http.Client httpClient,
  }) async => RunPlan.byFixedRules(history, const SymptomLog());

  @override
  Stream<DraftReply> reviseSession({
    required WorkoutContext context,
    required WorkoutTemplate draft,
    required http.Client httpClient,
    String? rejection,
  }) async* {
    revisions.add(context);
    revisedDrafts.add(draft);
    rejections.add(rejection);
    await hold?.future;
    if (failure case final failure?) throw failure;
    final reader = DraftReplyReader();
    final replyEdits = rejection == null ? edits : editsOnceTold ?? edits;
    final pieces = [
      '{"edits": [',
      for (final (index, edit) in replyEdits.indexed)
        '${index == 0 ? '' : ', '}${jsonEncode(edit)}',
      ']}',
    ];
    for (final (index, piece) in pieces.indexed) {
      if (index == 2) await holdAfterFirstEdit?.future;
      if (reader.add(piece)) yield reader.soFar;
    }
    yield reader.complete();
  }

  @override
  Future<LlmWorkoutSession> buildSession({
    required WorkoutContext context,
    required http.Client httpClient,
  }) async {
    received.add(context);
    if (failure case final failure?) throw failure;
    return const LlmResponseParser().parseWorkoutResponse(
      jsonEncode(reply ?? proposedSession()),
    );
  }
}

Map<String, Object?> proposedExercise(String name, {String? kind}) => {
  'name': name,
  'prescription': '3 x 8',
  'trainingKind': ?kind,
  'plannedSets': [
    for (var set = 0; set < 3; set++) {'type': 'working', 'reps': 8},
  ],
};

Map<String, Object?> proposedBlock(
  String title,
  List<Map<String, Object?>> exercises, {
  String type = 'strength',
}) => {
  'title': title,
  'type': type,
  'estimatedMinutes': 15,
  'exercises': exercises,
};

Map<String, Object?> proposedSession({
  String reason = 'You asked for something short.',
  List<Map<String, Object?>>? blocks,
}) => {
  'title': 'Kettlebells at home',
  'goal': 'Core and balance',
  'reason': reason,
  'blocks':
      blocks ??
      [
        proposedBlock('Kettlebells', [
          proposedExercise('Kettlebell Deadlift', kind: 'kettlebellFunctional'),
        ]),
      ],
};
