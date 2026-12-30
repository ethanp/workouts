import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/early_stopped_notifier.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/exercise/next_set_drafts.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/features/active_session/watch/session_to_watch_provider.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';

final _startedAt = DateTime.utc(2026, 12, 23, 9);

final _bird = WorkoutExercise(
  id: 'bird-dog',
  name: 'Bird dog',
  modality: ExerciseModality.reps,
  prescription: '6 each side',
  sidedness: Sidedness.oneSideAtATime,
  plannedSets: const [PlannedSet(reps: 6)],
);
final _squat = WorkoutExercise(
  id: 'squat',
  name: 'Barbell back squat',
  modality: ExerciseModality.reps,
  prescription: '3 x 5',
  equipment: 'Barbell',
  setMetricsStyle: ExerciseSetMetricsStyle.repsAndWeight,
  restDuration: const Duration(seconds: 90),
  plannedSets: [
    PlannedSet(type: PlannedSetType.warmup, reps: 8, weight: Weight.pounds(45)),
    for (var set = 0; set < 3; set++)
      PlannedSet(reps: 5, weight: Weight.pounds(115)),
  ],
);
const _plank = WorkoutExercise(
  id: 'plank',
  name: 'Side plank',
  modality: ExerciseModality.hold,
  prescription: '30s',
  setMetricsStyle: ExerciseSetMetricsStyle.durationOnly,
  plannedSets: [
    PlannedSet(duration: Duration(seconds: 30)),
    PlannedSet(duration: Duration(seconds: 30)),
  ],
);

SessionBlock _block(
  String id,
  WorkoutBlockType type,
  List<WorkoutExercise> exercises,
) => SessionBlock(
  id: id,
  sessionId: 'session',
  type: type,
  blockIndex: 0,
  exercises: exercises,
  logs: const [],
  targetDuration: const Duration(minutes: 10),
);

class _ActiveSession(final Session? _session) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => _session;

  void show(Session? session) => state = AsyncValue.data(session);

  /// Logs sets in the order given, a minute apart.
  void log(List<SessionSetLog> logs) {
    final Session session = state.requireValue!;
    show(
      session.copyWith(
        blocks: session.blocks.mapL(
          (block) => block.copyWith(
            logs: [
              for (final (index, log) in logs.indexed)
                if (log.sessionBlockId == block.id)
                  log.copyWith(
                    loggedAt: _startedAt.add(Duration(minutes: index)),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

SessionSetLog _log(
  String blockId,
  String exerciseId,
  int setIndex, {
  int? reps,
  Weight? weight,
}) => SessionSetLog(
  id: '$blockId-$exerciseId-$setIndex',
  sessionBlockId: blockId,
  exerciseId: exerciseId,
  setIndex: setIndex,
  reps: reps,
  weight: weight,
);

void main() {
  late ProviderContainer container;
  late ActiveTimerStore timerStore;
  late _ActiveSession activeSession;

  Future<Map<String, dynamic>?> onWatch() async {
    // The timer record and the cues each arrive a turn after they are asked for.
    for (var turn = 0; turn < 3; turn++) {
      await Future<void>.delayed(Duration.zero);
      await container.pump();
    }
    final json = container.read(sessionOnWatchJsonProvider).requireValue;
    return json == null ? null : jsonDecode(json) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> currentExercise() async =>
      (await onWatch())!['currentExercise'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> currentSet() async {
    final exercise = await currentExercise();
    return (exercise['sets'] as List)[exercise['currentSetIndex'] as int]
        as Map<String, dynamic>;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    timerStore = ActiveTimerStore(preferences);
    activeSession = _ActiveSession(
      Session(
        id: 'session',
        templateId: 'template',
        startedAt: _startedAt,
        blocks: [
          _block('warm', WorkoutBlockType.warmup, [_bird]),
          _block('lift', WorkoutBlockType.strength, [_squat, _plank]),
        ],
      ),
    );
    container = ProviderContainer.test(
      overrides: [
        activeSessionProvider.overrideWith(() => activeSession),
        activeTimerStoreProvider.overrideWithValue(timerStore),
        sharedPreferencesProvider.overrideWithValue(preferences),
        exerciseCuesProvider.overrideWith((_, _) => Stream.value(['Slow'])),
      ],
    );
    container.listen(sessionOnWatchJsonProvider, (_, _) {});
    await container.read(activeSessionProvider.future);
  });

  test('a fresh session starts on its first exercise, side by side', () async {
    final exercise = await currentExercise();
    expect(exercise['name'], 'Bird dog');
    expect(exercise['cues'], ['Slow']);
    expect(await currentSet(), {
      'position': 'Set 1 of 1',
      'kind': 'Side 1 of 2',
      'values': ['6 reps'],
      'intensity': null,
      'isLogged': false,
    });

    activeSession.log([_log('warm', 'bird-dog', 0, reps: 6)]);
    expect((await currentSet())['kind'], 'Side 2 of 2');
  });

  test('finishing a block moves on to the next one', () async {
    activeSession.log([
      _log('warm', 'bird-dog', 0, reps: 6),
      _log('warm', 'bird-dog', 1, reps: 6),
    ]);
    expect((await currentExercise())['name'], 'Barbell back squat');
    final set = await currentSet();
    expect(set['position'], 'Set 1 of 4');
    expect(set['kind'], 'Warmup');
    expect(set['values'], ['8 reps', '45lb']);
  });

  test('reps and weight changed on the phone show for the next set only, and '
      'return when its log is undone', () async {
    final warmUpLogs = [
      _log('warm', 'bird-dog', 0, reps: 6),
      _log('warm', 'bird-dog', 1, reps: 6),
    ];
    activeSession.log(warmUpLogs);
    final SessionBlock lift = (await container.read(
      activeSessionProvider.future,
    ))!.blocks.last;
    await onWatch();

    await container
        .read(nextSetDraftsProvider.notifier)
        .update(
          ExerciseSetPlanContext(block: lift, exercise: _squat),
          SetLogInput(reps: 10, weight: Weight.pounds(55)),
        );
    expect((await currentSet())['values'], ['10 reps', '55lb']);
    final sets = (await currentExercise())['sets'] as List;
    expect((sets[1] as Map)['values'], ['5 reps', '115lb']);

    activeSession.log([
      ...warmUpLogs,
      _log('lift', 'squat', 0, reps: 9, weight: Weight.pounds(65)),
    ]);
    expect((await currentSet())['position'], 'Set 2 of 4');
    expect((await currentSet())['values'], ['9 reps', '65lb']);

    activeSession.log(warmUpLogs);
    expect((await currentSet())['values'], ['10 reps', '55lb']);
  });

  test('exercises done out of order are followed', () async {
    activeSession.log([_log('lift', 'plank', 0)]);
    expect((await currentExercise())['name'], 'Side plank');

    activeSession.log([_log('lift', 'plank', 0), _log('lift', 'plank', 1)]);
    expect((await currentExercise())['name'], 'Barbell back squat');
  });

  test('the exercise whose timer is running is current', () async {
    final endsAt = DateTime.utc(2026, 12, 23, 9, 5);
    await timerStore.write(
      ActiveTimerRecord(
        sessionId: 'session',
        blockId: 'lift',
        exerciseId: 'plank',
        phase: TimerPhase.work,
        endsAt: endsAt,
      ),
    );
    final exercise = await currentExercise();
    expect(exercise['name'], 'Side plank');
    expect(exercise['timer'], {
      'phase': 'work',
      'endsAt': endsAt.millisecondsSinceEpoch / 1000,
      'pausedRemaining': null,
    });

    await timerStore.clear();
    expect((await currentExercise())['name'], 'Bird dog');
  });

  test('a timer left over from another session is ignored', () async {
    await timerStore.write(
      ActiveTimerRecord(
        sessionId: 'older',
        blockId: 'lift',
        exerciseId: 'plank',
        phase: TimerPhase.rest,
        endsAt: DateTime.utc(2026),
      ),
    );
    final exercise = await currentExercise();
    expect(exercise['name'], 'Bird dog');
    expect(exercise['timer'], isNull);
  });

  test('stopping an exercise early moves past it', () async {
    container
        .read(earlyStoppedProvider.notifier)
        .toggle(blockId: 'warm', exerciseId: 'bird-dog');
    expect((await currentExercise())['name'], 'Barbell back squat');
  });

  test('the next set carries over the weight just used', () async {
    activeSession.log([
      _log('lift', 'squat', 0, reps: 8, weight: Weight.pounds(45)),
      _log('lift', 'squat', 1, reps: 5, weight: Weight.pounds(125)),
    ]);
    final sets = (await currentExercise())['sets'] as List;
    expect(sets.map((set) => (set as Map)['values']), [
      ['8 reps', '45lb'],
      ['5 reps', '125lb'],
      ['5 reps', '125lb'],
      ['5 reps', '115lb'],
    ]);
  });

  test('no current exercise once every set is logged', () async {
    activeSession.log([
      for (var set = 0; set < 2; set++) _log('warm', 'bird-dog', set),
      for (var set = 0; set < 4; set++) _log('lift', 'squat', set),
      for (var set = 0; set < 2; set++) _log('lift', 'plank', set),
    ]);
    final session = (await onWatch())!;
    expect(session['currentExercise'], isNull);
    expect(
      (session['blocks'] as List).map((block) => (block as Map)['isComplete']),
      [true, true],
    );
  });

  test(
    'undo is offered for the set done last, in whichever exercise',
    () async {
      expect((await onWatch())!['lastLoggedSet'], isNull);

      activeSession.log([
        _log('lift', 'plank', 0),
        _log('lift', 'plank', 1),
        _log('warm', 'bird-dog', 0),
      ]);
      expect((await onWatch())!['lastLoggedSet'], {
        'blockId': 'warm',
        'exerciseId': 'bird-dog',
        'setIndex': 0,
      });

      activeSession.log([_log('lift', 'plank', 0), _log('lift', 'plank', 1)]);
      expect((await onWatch())!['lastLoggedSet'], {
        'blockId': 'lift',
        'exerciseId': 'plank',
        'setIndex': 1,
      });
    },
  );

  test('the clock leaves out pauses', () async {
    final pausedAt = _startedAt.add(const Duration(minutes: 20));
    final Session paused = activeSession.state.requireValue!.copyWith(
      isPaused: true,
      pausedAt: pausedAt,
      totalPausedDuration: const Duration(minutes: 5),
    );
    activeSession.show(paused);
    final session = (await onWatch())!;
    expect(
      (session['pausedAt'] as num) - (session['clockStartedAt'] as num),
      const Duration(minutes: 15).inSeconds,
    );
    expect(
      paused.elapsedAt(pausedAt.add(const Duration(hours: 1))),
      const Duration(minutes: 15),
    );
  });

  test('a session that ends clears the Watch', () async {
    expect(await onWatch(), isNotNull);
    activeSession.show(null);
    expect(await onWatch(), isNull);
  });
}
