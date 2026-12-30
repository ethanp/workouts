import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/dismissible_exercise_card.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

const _firstCue = 'Raise your arm with control.';
const _secondCue = 'Breathe steadily.';
const _exercise = WorkoutExercise(
  id: 'exercise',
  name: 'Wall slides',
  modality: ExerciseModality.reps,
  prescription: '10 reps',
  cues: [_firstCue, _secondCue],
);
const _block = SessionBlock(
  id: 'block',
  sessionId: 'session',
  type: WorkoutBlockType.mobility,
  blockIndex: 0,
  exercises: [_exercise],
  logs: [],
  targetDuration: Duration(minutes: 3),
);

void main() {
  late SharedPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  testWidgets(
    'mouse drag across cues copies separate lines without dismissing the card',
    (tester) async {
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(_exerciseScreen(preferences));
      await tester.pumpAndSettle();

      final TestGesture gesture = await tester.startGesture(
        _textEdge(tester, _secondCue, start: false),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(-8, 0));
      await gesture.moveTo(_textEdge(tester, _firstCue, start: true));
      await gesture.up();
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);

      expect(copied, '$_firstCue\n$_secondCue');
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tap(find.text('Form Cues'));
      await tester.pumpAndSettle();
      expect(find.text(_firstCue), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('swiping an exercise still offers to remove it on iOS', (
    tester,
  ) async {
    await tester.pumpWidget(_exerciseScreen(preferences));
    await tester.pumpAndSettle();

    await tester.fling(find.text(_firstCue), const Offset(-450, 0), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Remove Exercise?'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

Offset _textEdge(WidgetTester tester, String text, {required bool start}) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: find.text(text), matching: find.byType(RichText)),
  );
  final box = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: 0, extentOffset: text.length),
      )
      .single
      .toRect();
  return paragraph.localToGlobal(start ? box.centerLeft : box.centerRight);
}

Widget _exerciseScreen(SharedPreferences preferences) => ProviderScope(
  overrides: [
    activeSessionProvider.overrideWith(_TestSessionNotifier.new),
    sharedPreferencesProvider.overrideWithValue(preferences),
  ],
  child: MaterialApp(
    home: SelectionArea(
      child: Scaffold(
        body: SingleChildScrollView(
          child: DismissibleExerciseCard(
            block: _block,
            exercise: _exercise,
            isNextRecommended: false,
          ),
        ),
      ),
    ),
  ),
);

class _TestSessionNotifier() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => null;
}
