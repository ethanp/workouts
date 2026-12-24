import 'dart:async';

import 'package:ethan_utils/ethan_utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/models/health_permission_status.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/services/repositories/heart_rate_samples_repository_powersync.dart';
import 'package:workouts/services/health_kit_bridge.dart';

part 'health_kit_provider.g.dart';

const _log = ELogger('HeartRateRecording');

@riverpod
HealthKitBridge healthKitBridge(Ref ref) {
  return HealthKitBridge();
}

@riverpod
class HealthKitPermissionNotifier() extends _$HealthKitPermissionNotifier {
  @override
  Future<HealthPermissionStatus> build() async {
    final bridge = ref.watch(healthKitBridgeProvider);
    return bridge.getAuthorizationStatus();
  }

  /// Triggers the OS permission prompt and updates [state] to reflect the
  /// resulting authorization status.
  ///
  /// Pins the provider alive for the duration of the request so the
  /// surrounding `ref` survives the OS-dialog await even when no consumer
  /// is currently watching us. Without the pin, the auto-dispose default
  /// of `@riverpod` lets the provider be torn down between "set loading"
  /// and "set result" — `state =` then throws because its `Ref` is gone.
  Future<void> requestAuthorization() async {
    final keepAliveLink = ref.keepAlive();
    try {
      final bridge = ref.read(healthKitBridgeProvider);
      state = const AsyncValue.loading();
      state = await AsyncValue.guard(bridge.requestAuthorization);
    } finally {
      keepAliveLink.close();
    }
  }
}

/// Saves the Watch's heart rate readings while watched. Screens read them back
/// through `heartRateSamplesStreamProvider`.
@riverpod
void watchHeartRateRecording(Ref ref) {
  final StreamSubscription<HeartRateSample> readings = ref
      .read(healthKitBridgeProvider)
      .heartRateStream()
      .listen((sample) async {
        final String? sessionId =
            sample.sessionId.isEmpty || sample.sessionId == 'unknown'
            ? ref.read(activeSessionProvider).value?.id
            : sample.sessionId;
        if (sessionId == null) return;
        try {
          await ref
              .read(heartRateSamplesRepositoryPowerSyncProvider)
              .addSample(sample.copyWith(sessionId: sessionId));
        } catch (error, stackTrace) {
          _log.error('Could not save a heart rate reading', error, stackTrace);
        }
      });
  ref.onDispose(readings.cancel);
}
