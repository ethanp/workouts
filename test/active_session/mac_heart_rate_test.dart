import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_metrics_panel.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/services/health_kit_bridge.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('macOS does not subscribe to iOS workout health channels', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final messenger = binding.defaultBinaryMessenger;
    final channels = [
      const MethodChannel('com.workouts/heart_rate_stream'),
      const MethodChannel('com.workouts/health_inventory_progress'),
      const MethodChannel('com.workouts/health_import'),
    ];
    final calls = <String>[];
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
    }
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      for (final channel in channels) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    });

    final bridge = HealthKitBridge();
    final heartRate = bridge.heartRateStream().listen((_) {});
    final progress = bridge.inventoryInspectProgress().listen((_) {});
    final listing = await bridge.importCardioWorkouts(
      onProgress: (_) {},
      onWorkout: (_) async {},
    );
    await heartRate.cancel();
    await progress.cancel();

    expect(calls, isEmpty);
    expect(listing.listedCount, 0);
  });

  testWidgets(
    'shows synced BPM without a paired Watch connection on this device',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final startedAt = DateTime(2026, 12, 19);
      final session = Session(
        id: 'session',
        templateId: 'template',
        startedAt: startedAt,
        blocks: const [],
      );

      Future<void> showSamples(List<HeartRateSample> samples) =>
          tester.pumpWidget(
            ProviderScope(
              overrides: [
                sharedPreferencesProvider.overrideWithValue(preferences),
              ],
              child: MaterialApp(
                home: Scaffold(
                  body: SessionResumeMetricsPanel(
                    session: session,
                    heartRateSamples: samples,
                    watchConnected: null,
                    onTogglePause: () {},
                    onAddNote: () {},
                    onClockCutRequested: () {},
                  ),
                ),
              ),
            ),
          );

      await showSamples(const []);
      expect(find.textContaining('History → List'), findsOneWidget);

      await showSamples([
        HeartRateSample(
          id: 'sample',
          sessionId: session.id,
          timestamp: startedAt,
          bpm: 91,
          source: 'watch',
        ),
      ]);
      expect(find.textContaining('91 bpm'), findsOneWidget);
      expect(find.text('Watch offline'), findsNothing);
      expect(find.textContaining('History → List'), findsNothing);
    },
  );
}
