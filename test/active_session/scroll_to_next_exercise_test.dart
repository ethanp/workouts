import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/log_set_button.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/early_stopped_notifier.dart';
import 'package:workouts/features/active_session/session_resume_screen.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';

void main() {
  testWidgets('logging the last set scrolls smoothly to the next exercise', (
    tester,
  ) async {
    final _LoggableSession session = await _openSession(tester);

    session.logOneSet('a');
    await _settle(tester);
    expect(_listOffset(tester), 0, reason: 'one set of A is still left');

    session.logOneSet('a');
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final double offsetPartWay = _listOffset(tester);
    await _settle(tester);

    expect(offsetPartWay, greaterThan(0));
    expect(offsetPartWay, lessThan(_listOffset(tester)));
    _expectAtTopOfList(tester, 'Exercise b');
    expect(
      tester.widget<PageView>(find.byType(PageView)).controller!.page,
      0,
      reason: 'the block pager stays exactly on its page',
    );
  });

  testWidgets('tapping the log button for the last set scrolls on', (
    tester,
  ) async {
    await _openSession(tester);
    for (var set = 0; set < 2; set++) {
      final Finder logButton = find.byType(LogSetButton).first;
      await tester.ensureVisible(logButton);
      await tester.pump();
      await tester.tap(logButton);
      await _settle(tester);
    }
    _expectAtTopOfList(tester, 'Exercise b');
  });

  testWidgets('finished exercises in between are skipped, however far', (
    tester,
  ) async {
    final _LoggableSession session = await _openSession(
      tester,
      alreadyLogged: ['b', 'b', 'c', 'c', 'd', 'd', 'a'],
    );
    session.logOneSet('a');
    await _settle(tester);
    _expectAtTopOfList(tester, 'Exercise e');
  });

  testWidgets('an extra set on a finished exercise does not scroll', (
    tester,
  ) async {
    final _LoggableSession session = await _openSession(
      tester,
      alreadyLogged: ['a', 'a'],
    );
    session.logOneSet('a');
    await _settle(tester);
    expect(_listOffset(tester), 0);
  });

  testWidgets('finishing the block slides to the next block', (tester) async {
    final _LoggableSession session = await _openSession(
      tester,
      alreadyLogged: [
        for (final id in ['a', 'b', 'c', 'd', 'e', 'f']) ...[id, id],
      ]..removeLast(),
    );
    session.logOneSet('f');
    await _settle(tester);
    expect(tester.widget<PageView>(find.byType(PageView)).controller!.page, 1);
  });
}

Future<_LoggableSession> _openSession(
  WidgetTester tester, {
  List<String> alreadyLogged = const [],
}) async {
  tester.view.physicalSize = const Size(1206, 2622);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final SharedPreferences preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      activeSessionProvider.overrideWith(() => _LoggableSession(alreadyLogged)),
      heartRateSamplesStreamProvider('session')
          .overrideWith((ref) => Stream.value(const [])),
      for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'last'])
        exerciseCuesProvider(id).overrideWith((ref) => Stream.value(const [])),
    ],
  );
  addTearDown(container.dispose);
  container.listen(earlyStoppedProvider, (_, _) {});
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SessionResumeScreen(sessionId: 'session')),
    ),
  );
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await _settle(tester);
  return container.read(activeSessionProvider.notifier) as _LoggableSession;
}

/// The session clock ticks forever, so pumpAndSettle would never return.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 20; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Rect _listRect(WidgetTester tester) =>
    tester.getRect(find.byType(ReorderableListView));

double _listOffset(WidgetTester tester) => tester
    .widget<ReorderableListView>(find.byType(ReorderableListView))
    .scrollController!
    .offset;

void _expectAtTopOfList(WidgetTester tester, String exerciseName) {
  final double fromTop =
      tester.getRect(find.text(exerciseName)).top - _listRect(tester).top;
  expect(fromTop, inInclusiveRange(0, 100));
}

class _LoggableSession(final List<String> alreadyLogged)
    extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => Session(
    id: 'session',
    templateId: 'template',
    startedAt: clock.now(),
    blocks: [
      _block(0, ['a', 'b', 'c', 'd', 'e', 'f'], alreadyLogged),
      _block(1, ['last'], const []),
    ],
  );

  void logOneSet(String exerciseId) {
    final Session session = state.value!;
    final SessionBlock block = session.blocks.first;
    state = AsyncValue.data(
      session.copyWith(
        blocks: [
          block.copyWith(
            logs: [...block.logs, _log(exerciseId, block.logs.length)],
          ),
          session.blocks.last,
        ],
      ),
    );
  }

  @override
  Future<void> logSet({
    required SessionBlock block,
    required WorkoutExercise exercise,
    Weight? weight,
    int? reps,
    Duration? duration,
    int? unitRemaining,
    DateTime? doneAt,
  }) async => logOneSet(exercise.id);

  SessionBlock _block(
    int blockIndex,
    List<String> exerciseIds,
    List<String> loggedIds,
  ) => SessionBlock(
    id: 'block-$blockIndex',
    sessionId: 'session',
    type: WorkoutBlockType.strength,
    blockIndex: blockIndex,
    exercises: [
      for (final id in exerciseIds)
        WorkoutExercise(
          id: id,
          name: 'Exercise $id',
          modality: ExerciseModality.reps,
          prescription: '2 x 10',
          plannedSets: const [PlannedSet(reps: 10), PlannedSet(reps: 10)],
        ),
    ],
    logs: [for (final (setIndex, id) in loggedIds.indexed) _log(id, setIndex)],
    targetDuration: const Duration(minutes: 10),
  );

  SessionSetLog _log(String exerciseId, int setIndex) => SessionSetLog(
    id: 'log-$exerciseId-$setIndex',
    sessionBlockId: 'block-0',
    exerciseId: exerciseId,
    setIndex: setIndex,
    reps: 10,
  );
}
