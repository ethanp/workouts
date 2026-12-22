import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/models/library_exercise_spec.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/services/repositories/library_exercise_store.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

/// Lists, adds, edits, renames and deletes library exercises. One that a
/// session or template uses cannot be deleted.
class AgentApiExerciseRoutes({required final ProviderContainer container}) {
  void mount(Router router) {
    router
      ..get('/exercises', _listExercises)
      ..post('/exercises', _addExercises)
      ..patch('/exercises', _editExercises)
      ..post('/exercises/delete', _deleteExercises);
  }

  LibraryExerciseStore get _store =>
      container.read(libraryExerciseStoreProvider) ??
      (throw StateError('The library is still opening. Try again shortly.'));

  Future<List<WorkoutExercise>> _fetchExercises() =>
      container.read(templateRepositoryPowerSyncProvider).fetchExercises();

  Future<Response> _listExercises(Request request) async =>
      _exercises(await _fetchExercises());

  /// Adds every exercise in the request or, when one is invalid or already in
  /// the library, none of them.
  Future<Response> _addExercises(Request request) async {
    final List<WorkoutExercise> added = _objects(
      await request.readJsonObject(),
      'exercises',
    ).mapL(LibraryExerciseSpec.decode);
    await _store.addAll(added);
    return _exercises(added);
  }

  /// Applies edits in order, all or nothing.
  Future<Response> _editExercises(Request request) async {
    final List<Map<String, dynamic>> edits = _objects(
      await request.readJsonObject(),
      'edits',
    );
    final Map<String, WorkoutExercise> exerciseByName = {
      for (final exercise in await _fetchExercises()) exercise.name: exercise,
    };
    final Set<String> editedNames = {};
    for (final edit in edits) {
      final String name = edit.requiredString('exercise');
      final WorkoutExercise? exercise = exerciseByName[name];
      if (exercise == null) {
        throw ArgumentError('No library exercise is called "$name"');
      }
      final Object? changes = edit['changes'];
      if (changes is! Map<String, dynamic> || changes.isEmpty) {
        throw ArgumentError('"$name" needs changes');
      }
      exerciseByName[name] = LibraryExerciseSpec.applyChanges(
        exercise,
        changes,
      );
      editedNames.add(name);
    }
    final List<WorkoutExercise> edited = [
      for (final name in editedNames) exerciseByName[name]!,
    ];
    await _store.overwriteDetails(edited);
    return _exercises(edited);
  }

  Future<Response> _deleteExercises(Request request) async {
    final List<String> names = (await request.readJsonObject())
        .requiredStringList('exercises');
    await _store.deleteUnused(names);
    return jsonOk({'deleted': names});
  }

  List<Map<String, dynamic>> _objects(Map<String, dynamic> body, String key) {
    final Object? objects = body[key];
    if (objects is! List ||
        objects.isEmpty ||
        !objects.every((object) => object is Map<String, dynamic>)) {
      throw ArgumentError('"$key" must be a non-empty list of objects');
    }
    return objects.cast<Map<String, dynamic>>();
  }

  Response _exercises(List<WorkoutExercise> exercises) =>
      jsonOk({'exercises': exercises.mapL(LibraryExerciseSpec.encode)});
}
