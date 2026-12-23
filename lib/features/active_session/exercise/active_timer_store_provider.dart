import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:ethan_sync/ethan_sync.dart';

part 'active_timer_store_provider.g.dart';

@Riverpod(keepAlive: true)
ActiveTimerStore activeTimerStore(Ref ref) {
  return ActiveTimerStore(ref.watch(sharedPreferencesProvider));
}

/// The interval timer running or paused right now, on whichever exercise.
@riverpod
Stream<ActiveTimerRecord?> activeTimerRecord(Ref ref) =>
    ref.watch(activeTimerStoreProvider).watch();
