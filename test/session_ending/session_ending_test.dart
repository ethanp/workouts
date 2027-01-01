import 'package:clock/clock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store_provider.dart';
import 'package:workouts/features/active_session/session_resume/session_ending_screen.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_body.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/notifications/timer_notification_service.dart';
import 'package:workouts/services/notifications/timer_notification_service_provider.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

import '../support/fake_health_kit_bridge.dart';
import '../support/made_up_people.dart';
import '../support/rendered_screen.dart';

class _SessionRepository() extends Mock implements SessionRepositoryPowerSync;

class _TimerStore() extends Mock implements ActiveTimerStore;

class _TimerNotifications() extends Mock implements TimerNotificationService;

class _OpenedUrls() extends UrlLauncherPlatform {
  final List<String> opened = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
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
  List<Override> recorded(TrainingHistory history) => [
    trainingHistoryProvider.overrideWith(
      (ref) async => TrainingHistory(
        sessions: history.sessions,
        healthLog: history.healthLog,
        now: clock.now(),
      ),
    ),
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

  testWidgets('shows what improved, and Something hurt opens the question '
      'in Health', (tester) async {
    final urls = _OpenedUrls();
    UrlLauncherPlatform.instance = urls;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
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
        expect(find.text('Anything bothering you?'), findsNothing);
        await rendered.capture('ending_with_improvements');

        await tester.tap(find.text('Something hurt?'));
        await rendered.settle();

        expect(urls.opened, ['healthnotes://bothering']);
      },
    );
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('says nothing about improvement when there was none, and eases '
      'the cardio line for a sore ankle', (tester) async {
    await showEnding(
      tester,
      unchanged,
      TrainingHistory(
        sessions: MadeUpPerson.b().sessions,
        healthLog: MadeUpPerson(
          healthNotes: [
            {
              ...MadeUpPerson.healthNote(
                daysAgo: 0,
                symptoms: const [MadeUpPerson.soreLeftAnkle],
              ),
              'date_time': clock.now().toIso8601String(),
            },
          ],
        ).healthLog,
        now: clock.now(),
      ),
      body: (rendered) async {
        expect(find.text('What improved'), findsNothing);
        expect(find.textContaining('easy on your legs'), findsOneWidget);
        await rendered.capture('ending_without_improvements');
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

    testWidgets('the session is saved before the ending', (tester) async {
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
