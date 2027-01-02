import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/balance/run_plan.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/services/llm/llm_service.dart';

import '../support/made_up_people.dart';

/// Answers with [reply], or not at all while it is null.
class _Coach() extends Fake implements LlmProxy {
  String? reply;
  final List<String> asked = [];

  @override
  Future<String> askForJson({
    required String systemPrompt,
    required String userPrompt,
    int maxCompletionTokens = 2000,
    http.Client? httpClient,
  }) async {
    asked.add(userPrompt);
    return reply ?? (throw LlmRequestException('made-up outage'));
  }
}

void main() {
  final history = MadeUpPerson.a().history;
  final earned = RunPlan.earnedWalkJog(history).walkJog;
  late _Coach coach;
  late List<Map<String, dynamic>> noteRows;
  var isHealthReachable = true;

  void note(String major, String minor, {int daysAgo = 0}) => noteRows.add({
    'date_time': history.now.shiftedByDays(-daysAgo).toIso8601String(),
    'symptoms_list': jsonEncode([
      {'major_component': major, 'minor_component': minor, 'severity_level': 5},
    ]),
  });

  Future<RunPlan> plan() =>
      LlmService(
        llmProxy: coach,
        symptomLogReader: SymptomLogReader(
          postgrestUrl: 'http://health',
          readOnlyToken: 'read-only',
        ),
      ).planRun(
        history,
        httpClient: MockClient((request) async {
          if (!isHealthReachable) throw http.ClientException('offline');
          return http.Response(
            jsonEncode(request.url.path == '/conditions' ? [] : noteRows),
            200,
          );
        }),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    coach = _Coach();
    noteRows = [];
    isHealthReachable = true;
  });

  test('the coach decides, from the Health log among the rest', () async {
    note('Pain', 'Right shin');
    coach.reply = '{"run":false,"reason":"Your shin gets a rest."}';

    final answer = await plan();

    expect(answer, isA<RunAnotherDay>());
    expect(answer.reason, 'Your shin gets a rest.');
    expect(coach.asked.single, contains('Pain (Right shin): 5/10 today'));
  });

  test('the coach is not given a harder walk-jog than was earned', () async {
    coach.reply = '{"run":true,"step":99,"reason":"Go."}';

    expect((await plan() as WalkJogToday).walkJog, earned);
  });

  test('the coach is asked again only when something has changed', () async {
    coach.reply = '{"run":true,"step":1,"reason":"Easy."}';
    await plan();
    await plan();
    expect(coach.asked, hasLength(1));

    note('Headache', 'sinus');
    await plan();
    expect(coach.asked, hasLength(2));
  });

  test(
    'without the coach, a current leg or foot symptom means no run',
    () async {
      note('Pain', 'Top of left foot', daysAgo: 2);

      expect(await plan(), isA<RunAnotherDay>());
    },
  );

  test(
    'without the coach, older or other symptoms leave the rules be',
    () async {
      final withNothingLogged = await plan();
      note('Pain', 'Right shin', daysAgo: 3);
      note('Pain', 'Right arm nerve');

      expect((await plan()).coachNote, withNothingLogged.coachNote);
    },
  );

  test('a current symptom stays known while Health is unreachable', () async {
    note('Pain', 'Right shin');
    await plan();
    isHealthReachable = false;

    final answer = await plan();

    expect(answer, isA<RunAnotherDay>());
    expect(answer.reason, contains('right shin'));
  });
}
