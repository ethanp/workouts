import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/workout_template.dart';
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

  /// While set, the reply to a change waits for it.
  Completer<void>? hold;

  /// The draft and context of each change asked for.
  final List<WorkoutTemplate> revisedDrafts = [];
  final List<WorkoutContext> revisions = [];

  @override
  Future<List<DraftChange>> reviseSession({
    required WorkoutContext context,
    required WorkoutTemplate draft,
    required http.Client httpClient,
  }) async {
    revisions.add(context);
    revisedDrafts.add(draft);
    await hold?.future;
    if (failure case final failure?) throw failure;
    return const LlmResponseParser().parseDraftChanges(
      jsonEncode({
        'choices': [
          {
            'message': {
              'content': jsonEncode({'edits': edits}),
            },
          },
        ],
      }),
    );
  }

  @override
  Future<LlmWorkoutSession> buildSession({
    required WorkoutContext context,
    required http.Client httpClient,
  }) async {
    received.add(context);
    if (failure case final failure?) throw failure;
    return const LlmResponseParser().parseWorkoutResponse(
      jsonEncode({
        'choices': [
          {
            'message': {'content': jsonEncode(reply ?? proposedSession())},
          },
        ],
      }),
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
