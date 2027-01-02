import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_workout_prompt.dart';

import '../support/made_up_people.dart';

Map<String, dynamic> _note(
  DateTime at, {
  List<(String, String, int)> symptoms = const [],
  String conditionId = '',
}) => {
  'date_time': at.toIso8601String(),
  'symptoms_list': jsonEncode([
    for (final (major, minor, severity) in symptoms)
      {
        'major_component': major,
        'minor_component': minor,
        'severity_level': severity,
        'additional_notes': '',
        'condition_id': conditionId,
      },
  ]),
};

void main() {
  final history = MadeUpPerson.a().history;
  final context = WorkoutContext(
    request: const SessionRequest(words: 'gym please'),
    history: history,
  );
  final now = MadeUpPerson.now;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  http.Client server({int status = 200}) => MockClient((request) async {
    final rows = request.url.path == '/conditions'
        ? [
            {
              'id': 'neck',
              'name': 'Stiff neck',
              'start_date': '2026-01-05T00:00:00+00:00',
              'end_date': null,
              'condition_status': 'active',
            },
          ]
        : [
            _note(
              now.subtract(const Duration(days: 3)),
              symptoms: [('Headache', 'sinus', 8)],
            ),
            _note(
              now,
              symptoms: [('headache', 'sinus', 2)],
              conditionId: 'neck',
            ),
          ];
    return http.Response(jsonEncode(rows), status);
  });

  test('the coach is told of recent symptoms and ongoing conditions', () async {
    final symptomLog = (await SymptomLogReader(
      postgrestUrl: 'http://health',
      readOnlyToken: 'read-only',
    ).read(server())).symptomsAsOf(now);

    final prompt = const LlmWorkoutPromptBuilder().buildUserPrompt(
      context,
      symptomLog: symptomLog,
    );

    expect(prompt, contains('## Health log, last 14 days'));
    expect(prompt, contains('- Condition: Stiff neck, ongoing since'));
    expect(prompt, contains('last logged today'));
    expect(
      prompt,
      contains('- headache (sinus): 2/10 today, noted 2 times, worst 8/10'),
    );
  });

  test("Health is asked with the read-only token, not the app's own", () async {
    final authorizations = <String?>[];
    await SymptomLogReader(
      postgrestUrl: 'http://health',
      readOnlyToken: 'read-only',
    ).read(
      MockClient((request) async {
        authorizations.add(request.headers['authorization']);
        return http.Response('[]', 200);
      }),
    );
    expect(authorizations, ['Bearer read-only', 'Bearer read-only']);
  });

  test('a Health server that fails leaves the session buildable', () async {
    final symptomLog = (await SymptomLogReader(
      postgrestUrl: 'http://health',
      readOnlyToken: 'read-only',
    ).read(server(status: 500))).symptomsAsOf(now);

    expect(
      const LlmWorkoutPromptBuilder().buildUserPrompt(
        context,
        symptomLog: symptomLog,
      ),
      isNot(contains('## Health log')),
    );
  });

  test('a server out of reach leaves the copy of what was last read', () async {
    final reader = SymptomLogReader(
      postgrestUrl: 'http://health',
      readOnlyToken: 'read-only',
    );
    await reader.read(server(), now: now);

    final offline = await reader.read(server(status: 500), now: now);

    final symptom = offline.symptomsAsOf(now).symptoms.single;
    expect((symptom.worstSeverity, symptom.latestSeverity), (8, 2));
    expect((await reader.savedCopy()).symptomsAsOf(now).symptoms, hasLength(1));
  });
}
