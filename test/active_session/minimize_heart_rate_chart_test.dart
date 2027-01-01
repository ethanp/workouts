import 'package:clock/clock.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_body.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/providers/health_kit_provider.dart';
import 'package:workouts/providers/heart_rate_samples_provider.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/widgets/heart_rate_and_speed_chart.dart';

import '../support/rendered_screen.dart';

void main() {
  late SharedPreferences preferences;
  final startedAt = clock.now().subtract(const Duration(minutes: 20));
  final session = Session(
    id: 'session',
    templateId: 'template',
    startedAt: startedAt,
    blocks: [
      for (final (blockIndex, type) in [
        WorkoutBlockType.warmup,
        WorkoutBlockType.strength,
      ].indexed)
        SessionBlock(
          id: 'block-$blockIndex',
          sessionId: 'session',
          type: type,
          blockIndex: blockIndex,
          exercises: const [],
          logs: const [],
          targetDuration: const Duration(minutes: 5),
        ),
    ],
  );
  final samples = [
    for (var minute = 0; minute < 20; minute++)
      HeartRateSample(
        id: 'sample-$minute',
        sessionId: session.id,
        timestamp: startedAt.add(Duration(minutes: minute)),
        bpm: 90 + (minute * 7) % 40,
        source: 'watch',
      ),
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
  });

  Future<void> showSession(
    WidgetTester tester,
    Future<void> Function(ERenderedScreen rendered) body,
  ) => showWorkoutsScreen(
    tester,
    home: ColoredBox(
      color: EColors.background,
      child: SessionResumeBody(session: session),
    ),
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      activeSessionProvider.overrideWith(() => _OpenSession(session)),
      watchHeartRateRecordingProvider.overrideWith((ref) {}),
      heartRateSamplesStreamProvider(session.id)
          .overrideWith((ref) => Stream.value(samples)),
      watchConnectionStatusProvider.overrideWith((ref) => Stream.value(true)),
    ],
    body: body,
  );

  final chart = find.byType(HeartRateAndSpeedChart);
  final bpmLine = find.textContaining('${samples.last.bpm} bpm');

  testWidgets('minimizing gives the chart height to the workout and keeps the '
      'bpm in view', (tester) async {
    await showSession(tester, (rendered) async {
      expect(chart, findsOneWidget);
      final double fullPagerHeight = tester
          .getSize(find.byType(PageView))
          .height;
      await rendered.capture('heart_rate_chart_shown');

      await tester.tap(bpmLine);
      await rendered.settle();
      expect(chart, findsNothing);
      expect(bpmLine, findsOneWidget);
      expect(
        tester.getSize(find.byType(PageView)).height,
        greaterThan(fullPagerHeight + 150),
      );
      await rendered.capture('heart_rate_chart_minimized');

      await tester.tap(bpmLine);
      await rendered.settle();
      expect(chart, findsOneWidget);
      expect(tester.getSize(find.byType(PageView)).height, fullPagerHeight);
    });
  });

  testWidgets('a minimized chart stays minimized when the screen is reopened', (
    tester,
  ) async {
    await showSession(tester, (rendered) async {
      await tester.tap(bpmLine);
      await rendered.settle();
    });
    await tester.pumpWidget(const SizedBox());
    await showSession(tester, (rendered) async {
      expect(chart, findsNothing);
      expect(bpmLine, findsOneWidget);
    });
  });
}

class _OpenSession(final Session _session) extends ActiveSessionNotifier {
  @override
  Future<Session?> build() async => _session;
}
