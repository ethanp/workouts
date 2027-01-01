import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/session_resume_screen.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';

void main() {
  testWidgets('long-press selecting after swiping away from selected text', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeSessionProvider.overrideWith(_TwoBlockSession.new),
          heartRateSamplesStreamProvider('session')
              .overrideWith((ref) => Stream.value(const [])),
        ],
        child: const MaterialApp(
          home: SessionResumeScreen(sessionId: 'session'),
        ),
      ),
    );
    await tester.pump();

    // Empty blocks count as done, so the screen slides to the second one.
    Future<void> settle() async {
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await tester.fling(find.byType(PageView), const Offset(600, 0), 2000);
    await settle();
    await tester.longPress(find.text('Warmup'));
    await tester.pump();
    await tester.fling(find.byType(PageView), const Offset(-600, 0), 2000);
    await settle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Strength')),
    );
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(const Offset(40, 120));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

class _TwoBlockSession() extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => Session(
    id: 'session',
    templateId: 'template',
    startedAt: clock.now(),
    blocks: [
      _emptyBlock(0, WorkoutBlockType.warmup),
      _emptyBlock(1, WorkoutBlockType.strength),
    ],
  );

  SessionBlock _emptyBlock(int blockIndex, WorkoutBlockType type) =>
      SessionBlock(
        id: 'block-$blockIndex',
        sessionId: 'session',
        type: type,
        blockIndex: blockIndex,
        exercises: const [],
        logs: const [],
        targetDuration: const Duration(minutes: 5),
      );
}
