import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the session screen shows heart rate as one line without its chart.
/// Kept on this device, so the choice also holds for later sessions.
class HeartRateChartMinimized() extends Notifier<bool> {
  static const _prefsKey = 'session_heart_rate_chart_minimized';

  @override
  bool build() =>
      ref.watch(sharedPreferencesProvider).getBool(_prefsKey) ?? false;

  Future<void> toggle() async {
    state = !state;
    await ref.read(sharedPreferencesProvider).setBool(_prefsKey, state);
  }
}

final heartRateChartMinimizedProvider =
    NotifierProvider<HeartRateChartMinimized, bool>(
      HeartRateChartMinimized.new,
    );
