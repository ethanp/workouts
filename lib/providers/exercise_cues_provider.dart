import 'package:ethan_sync/ethan_sync.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';

part 'exercise_cues_provider.g.dart';

@riverpod
LibraryExerciseStore? libraryExerciseStore(Ref ref) {
  final database = ref.watch(powerSyncDatabaseProvider).value;
  return database == null ? null : LibraryExerciseStore(database);
}

@riverpod
Stream<List<String>?> exerciseCues(Ref ref, String exerciseId) =>
    ref.watch(libraryExerciseStoreProvider)?.watchCues(exerciseId) ??
    const Stream.empty();
