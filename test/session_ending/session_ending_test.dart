import 'dart:async';

import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/session_resume/session_ending_screen.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_body.dart';
import 'package:workouts/features/body_check_in/body_check_in_sheet.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/notifications/timer_notification_service.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';
import 'package:workouts/services/llm/llm_body_check_in_prompt.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/quick_do_marks_repository.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

import '../support/fake_body_check_in_coach.dart';
import '../support/fake_health_kit_bridge.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

class _SessionRepository() extends Mock implements SessionRepositoryPowerSync;

class _TimerStore() extends Mock implements ActiveTimerStore;

class _TimerNotifications() extends Mock implements TimerNotificationService;

class _SavedCheckIns() extends Fake implements BodyCheckInsRepository {
  final List<BodyCheckIn> saved = [];
  final _changes = StreamController<void>.broadcast();
  Stream<void> get changes => _changes.stream;

  @override
  Future<void> save(BodyCheckIn checkIn) async {
    saved
      ..removeWhere((earlier) => earlier.id == checkIn.id)
      ..add(checkIn);
    _changes.add(null);
  }
}

class _OpenSession(final Session _session) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => _session;
}

void main() {
  final MadeUpPerson improver = MadeUpPerson.a();
  final Session finished = improver.sessions.last;
  final Session unchanged = MadeUpPerson.b().sessions.last;
  late _SavedCheckIns checkIns;

  late FakeBodyCheckInCoach coach;

  setUp(() {
    checkIns = _SavedCheckIns();
    coach = FakeBodyCheckInCoach(
      const BodyCheckInReading(
        complaints: [BodyComplaint(majorComponent: 'Back', severityLevel: 3)],
        quickDoSwaps: [],
      ),
    );
  });

  List<Override> recorded(TrainingHistory history) => [
    bodyCheckInsRepositoryProvider.overrideWithValue(checkIns),
    quickDoMarksProvider.overrideWithValue(const AsyncData([])),
    llmServiceProvider.overrideWithValue(coach),
    // Follows what is saved, as the real provider does.
    trainingHistoryProvider.overrideWith((ref) async {
      final subscription = checkIns.changes.listen((_) => ref.invalidateSelf());
      ref.onDispose(subscription.cancel);
      return TrainingHistory(
        sessions: history.sessions,
        checkIns: [...history.checkIns, ...checkIns.saved],
        now: clock.now(),
      );
    }),
  ];

  Future<void> showEnding(
    WidgetTester tester,
    Session session,
    TrainingHistory history, {
    required Future<void> Function(ERenderedScreen rendered) body,
    EScreenFixture screen = EScreenFixture.ethansIphone,
  }) => showWorkoutsScreen(
    tester,
    screen: screen,
    home: SessionEndingScreen(finishedSession: session),
    overrides: recorded(history),
    body: body,
  );

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
  }

  testWidgets('shows what improved, and one tap saves an all-good check-in '
      'with the session id', (tester) async {
    await showEnding(
      tester,
      finished,
      improver.history,
      body: (rendered) async {
        expect(find.text('What improved'), findsOneWidget);
        expect(find.textContaining('Back Squat: 135 lb x 5'), findsOneWidget);
        expect(
          find.text('Cardio next? Start it on your Watch.'),
          findsOneWidget,
        );
        await rendered.capture('ending_with_improvements');

        await tap(tester, find.text('All good'));
        await rendered.settle();

        expect(checkIns.saved.single.isAllGood, isTrue);
        expect(checkIns.saved.single.sessionId, finished.id);
        await rendered.capture('ending_answered');
      },
    );
  });

  testWidgets('says nothing about improvement when there was none', (
    tester,
  ) async {
    await showEnding(
      tester,
      unchanged,
      MadeUpPerson.b().history,
      body: (rendered) async {
        expect(find.text('What improved'), findsNothing);
        expect(find.text('Anything bothering you?'), findsOneWidget);
        await rendered.capture('ending_without_improvements');
      },
    );
  });

  testWidgets('typed words are saved with the symptoms read from them, and a '
      'sore ankle rules out running', (tester) async {
    coach.reading = const BodyCheckInReading(
      complaints: [
        BodyComplaint(majorComponent: 'Back', severityLevel: 3),
        BodyComplaint(
          majorComponent: 'Ankle',
          minorComponent: 'Left outer',
          severityLevel: 8,
          notes: 'rolled it on the stairs',
        ),
      ],
      quickDoSwaps: [],
    );
    await showEnding(
      tester,
      finished,
      improver.history,
      body: (rendered) async {
        const words = 'back tight, rolled my left ankle on the stairs';
        await tester.enterText(find.byType(TextField), words);
        await tester.pump();
        await tap(tester, find.text('Save'));
        await rendered.settle();

        expect(coach.heard, [words]);
        expect(checkIns.saved.single.words, words);
        expect(checkIns.saved.single.complaints.map((c) => c.label), [
          'Back',
          'Left outer ankle',
        ]);
        expect(find.text('8/10'), findsOneWidget);
        expect(find.textContaining('leave out jumping'), findsOneWidget);
        expect(find.textContaining('easy on the ankle'), findsOneWidget);
        await rendered.capture('ending_complaint_saved');

        await tap(tester, find.text('Change'));
        expect(find.widgetWithText(TextField, words), findsOneWidget);
      },
    );
  });

  testWidgets('lays out in a Mac window', (tester) async {
    await showEnding(
      tester,
      finished,
      improver.history,
      screen: EScreenFixture.macWindow(width: 1100, height: 800),
      body: (rendered) async => rendered.capture('mac_ending'),
    );
  });

  testWidgets('the sheet closes once answered, without a session id', (
    tester,
  ) async {
    await showWorkoutsScreen(
      tester,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => BodyCheckInSheet.show(context),
              child: const Text('Log'),
            ),
          ),
        ),
      ),
      overrides: recorded(improver.history),
      body: (rendered) async {
        await tester.tap(find.text('Log'));
        await rendered.settle();
        await rendered.capture('check_in_sheet_nothing_picked');

        await tester.tap(find.text('All good'));
        await rendered.settle();

        expect(find.text('All good'), findsNothing);
        expect(find.text('Log'), findsOneWidget);
        expect(checkIns.saved.single.sessionId, isNull);
      },
    );
  });

  group('finishing', () {
    late _SessionRepository repository;

    setUpAll(() => registerFallbackValue(finished));

    setUp(() {
      repository = _SessionRepository();
      when(() => repository.completeSession(any())).thenAnswer((_) async {});
      when(() => repository.discardSession(any())).thenAnswer((_) async {});
      when(() => repository.watchSessionById(any()))
          .thenAnswer((_) => const Stream.empty());
    });

    Future<void> showOpenSession(
      WidgetTester tester, {
      required Future<void> Function(ERenderedScreen rendered) body,
    }) async {
      final Session open = finished.copyWith(completedAt: null);
      SharedPreferences.setMockInitialValues({});
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final timerStore = _TimerStore();
      final notifications = _TimerNotifications();
      when(timerStore.clear).thenAnswer((_) async {});
      when(notifications.cancel).thenAnswer((_) async {});
      return showWorkoutsScreen(
        tester,
        // As WorkoutsHome does: the session screen goes once nothing is open.
        home: Consumer(
          builder: (context, ref, _) =>
              ref.watch(activeSessionProvider).value == null
              ? const Scaffold(body: Text('Home'))
              : SessionResumeBody(session: open),
        ),
        overrides: [
          ...recorded(improver.history),
          healthKitBridgeProvider.overrideWithValue(FakeHealthKitBridge()),
          activeSessionProvider.overrideWith(() => _OpenSession(open)),
          sessionRepositoryPowerSyncProvider.overrideWithValue(repository),
          activeTimerStoreProvider.overrideWithValue(timerStore),
          sharedPreferencesProvider.overrideWithValue(preferences),
          timerNotificationServiceProvider.overrideWithValue(notifications),
          heartRateSamplesStreamProvider(open.id)
              .overrideWith((ref) => Stream.value(const [])),
        ],
        body: body,
      );
    }

    testWidgets('the session is saved before the ending, and skipping saves '
        'no check-in', (tester) async {
      await showOpenSession(
        tester,
        body: (rendered) async {
          await tester.tap(find.text('Finish'));
          await rendered.settle();
          await tester.tap(find.text('Save Session'));
          await rendered.settle();

          verify(() => repository.completeSession(any())).called(1);
          expect(find.byType(SessionEndingScreen), findsOneWidget);

          await tester.tap(find.text('Done'));
          await rendered.settle();

          expect(find.text('Home'), findsOneWidget);
          expect(checkIns.saved, isEmpty);
          verifyNever(() => repository.discardSession(any()));
        },
      );
    });

    testWidgets('discarding asks first', (tester) async {
      await showOpenSession(
        tester,
        body: (rendered) async {
          await tester.tap(find.text('Finish'));
          await rendered.settle();
          await tester.tap(find.text('Discard Session'));
          await rendered.settle();
          await tester.tap(find.text('Cancel'));
          await rendered.settle();
          verifyNever(() => repository.discardSession(any()));

          await tester.tap(find.text('Finish'));
          await rendered.settle();
          await tester.tap(find.text('Discard Session'));
          await rendered.settle();
          await tester.tap(find.text('Discard'));
          await rendered.settle();

          verify(() => repository.discardSession(finished.id)).called(1);
          expect(find.byType(SessionEndingScreen), findsNothing);
          verifyNever(() => repository.completeSession(any()));
        },
      );
    });
  });
}
