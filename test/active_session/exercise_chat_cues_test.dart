import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise_chat/exercise_chat_screen.dart';
import 'package:workouts/models/chat_message.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

const _exercise = WorkoutExercise(
  id: 'wall-slide',
  name: 'Forearm wall slide',
  modality: ExerciseModality.reps,
  prescription: '10 reps',
  cues: ['Keep your ribs down.'],
);

void main() {
  testWidgets(
    'automatically saves a form clarification after the coach reply',
    (tester) async {
      final store = _CueStore();
      final coach = _Coach(
        edit: const ExerciseCueEdit(
          cue: 'Keep both forearms against the wall as you slide.',
          replaces: null,
        ),
      );
      await _ask(tester, store, coach, 'Where should my forearms go?');

      expect(coach.conversation.map((message) => message.content), [
        'Where should my forearms go?',
        _Coach.answer,
      ]);
      expect(store.exerciseIds, [_exercise.id]);
      expect(store.cues, [
        'Keep your ribs down.',
        'Keep both forearms against the wall as you slide.',
      ]);
      expect(find.text('Form cue updated'), findsOneWidget);
    },
  );

  testWidgets('a coach reply without an edit leaves cues alone', (
    tester,
  ) async {
    final store = _CueStore();
    await _ask(tester, store, _Coach(edit: null), 'What are the benefits?');

    expect(store.cues, _exercise.cues);
    expect(store.exerciseIds, isEmpty);
    expect(find.text('Form cue updated'), findsNothing);
  });
}

Future<void> _ask(
  WidgetTester tester,
  _CueStore store,
  _Coach coach,
  String question,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        libraryExerciseStoreProvider.overrideWith((_) => store),
        llmServiceProvider.overrideWith((_) => coach),
      ],
      child: const MaterialApp(home: ExerciseChatScreen(exercise: _exercise)),
    ),
  );
  await tester.enterText(find.byType(TextField), question);
  await tester.tap(find.byIcon(Icons.arrow_circle_up));
  await tester.pumpAndSettle();
  expect(find.text(_Coach.answer), findsOneWidget);
}

class _CueStore() extends Fake implements LibraryExerciseStore {
  final List<String> exerciseIds = [];
  List<String> cues = _exercise.cues;

  @override
  Stream<List<String>?> watchCues(String exerciseId) => Stream.value(cues);

  @override
  Future<bool> applyCueEdit(String exerciseId, ExerciseCueEdit edit) async {
    exerciseIds.add(exerciseId);
    cues = edit.applyTo(cues)!;
    return true;
  }
}

class _Coach({required final ExerciseCueEdit? edit})
    extends Fake
    implements LlmService {
  static const answer = 'Keep your forearms supported as you slide.';
  List<ChatMessage> conversation = [];

  @override
  Stream<String> streamChat({
    required String systemPrompt,
    required List<ChatMessage> history,
    required http.Client httpClient,
    int maxTokens = 800,
  }) => Stream.value(answer);

  @override
  Future<ExerciseCueEdit?> suggestFormCue({
    required WorkoutExercise exercise,
    required List<ChatMessage> conversation,
  }) async {
    this.conversation = conversation;
    return edit;
  }
}
