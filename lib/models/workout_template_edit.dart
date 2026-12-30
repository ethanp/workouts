import 'dart:convert';

/// Small changes to a template, in the order an agent lists them: swap one
/// exercise, add another, change a weight, without resending the workout.
///
/// Each operation is an object with an `op` and these fields. A `block` is
/// addressed by its title (case ignored) or its 1-based number; an `exercise`
/// by its name within that block. `position` is 1-based.
///
/// - `updateTemplate`: `changes` of `name`, `goal`, `notes`
/// - `addBlock`: `block` (a full block), optional `position`
/// - `updateBlock`: `block`, `changes` of `title`, `type`, `targetSeconds`,
///   `description`, `rounds`
/// - `removeBlock`: `block`
/// - `addExercise`: `block`, `exercise` (a full exercise), optional `position`
/// - `replaceExercise`: `block`, `exercise` (the name to replace), `with` (a
///   full exercise)
/// - `updateExercise`: `block`, `exercise`, `changes` of any exercise field.
///   Giving `plannedSets` replaces `reps`/`durationSeconds`/`weightKg`/`sets`,
///   and giving any of those replaces `plannedSets`. A `null` value removes
///   an optional field.
/// - `moveExercise`: `block`, `exercise`, `position`
/// - `removeExercise`: `block`, `exercise`
class WorkoutTemplateEdit(final List<Map<String, dynamic>> operations) {
  factory fromJson(Map<String, dynamic> json) {
    final Object? listedOperations = json['operations'];
    if (listedOperations is! List || listedOperations.isEmpty) {
      throw ArgumentError('operations must be a non-empty list');
    }
    final List<Map<String, dynamic>> operations = [];
    for (final (operationIndex, operation) in listedOperations.indexed) {
      if (operation is! Map<String, dynamic>) {
        throw ArgumentError('operations[$operationIndex] must be an object');
      }
      operations.add(operation);
    }
    return WorkoutTemplateEdit(operations);
  }

  /// Returns [spec] with every operation applied in order. [spec] itself is
  /// untouched, and an operation that cannot apply throws [ArgumentError]
  /// naming it, so nothing is half-edited. The result is not yet validated as
  /// a template: decoding it with `WorkoutTemplateSpec` does that.
  Map<String, dynamic> applyTo(Map<String, dynamic> spec) {
    final _EditableSpec editableSpec = _EditableSpec(
      jsonDecode(jsonEncode(spec)) as Map<String, dynamic>,
    );
    for (final (operationIndex, operation) in operations.indexed) {
      editableSpec.apply(operation, 'operations[$operationIndex]');
    }
    return editableSpec.spec;
  }
}

class _EditableSpec(final Map<String, dynamic> spec) {
  static const _templateKeys = {'name', 'goal', 'notes'};
  static const _blockKeys = {
    'title',
    'type',
    'targetSeconds',
    'description',
    'rounds',
  };
  static const _uniformSetKeys = {
    'reps',
    'durationSeconds',
    'weightKg',
    'sets',
  };
  static const _exerciseKeys = {
    'name',
    'modality',
    'plannedSets',
    'sidedness',
    'restSeconds',
    'setupSeconds',
    'equipment',
    'cues',
    'muscleGroup',
    'trainingKind',
    'looksAfter',
    ..._uniformSetKeys,
  };

  late final Map<String, void Function(Map<String, dynamic>, String)>
  _operationsByName = {
    'updateTemplate': _updateTemplate,
    'addBlock': _addBlock,
    'updateBlock': _updateBlock,
    'removeBlock': _removeBlock,
    'addExercise': _addExercise,
    'replaceExercise': _replaceExercise,
    'updateExercise': _updateExercise,
    'moveExercise': _moveExercise,
    'removeExercise': _removeExercise,
  };

  List<dynamic> get _blocks => spec['blocks'] as List<dynamic>;

  void apply(Map<String, dynamic> operation, String path) {
    final Object? operationName = operation['op'];
    final void Function(Map<String, dynamic>, String)? run =
        _operationsByName[operationName];
    if (run == null) {
      throw ArgumentError(
        '$path.op must be one of ${_operationsByName.keys.join(', ')}',
      );
    }
    run(operation, path);
  }

  void _updateTemplate(Map<String, dynamic> operation, String path) =>
      _merge(spec, _requiredChanges(operation, path, editable: _templateKeys));

  void _addBlock(Map<String, dynamic> operation, String path) => _blocks.insert(
    _insertionIndex(operation, path, _blocks.length),
    _requiredObject(operation, 'block', path),
  );

  void _updateBlock(Map<String, dynamic> operation, String path) => _merge(
    _blocks[_blockIndex(operation, path)] as Map<String, dynamic>,
    _requiredChanges(operation, path, editable: _blockKeys),
  );

  void _removeBlock(Map<String, dynamic> operation, String path) =>
      _blocks.removeAt(_blockIndex(operation, path));

  void _addExercise(Map<String, dynamic> operation, String path) {
    final List<dynamic> exercises = _exercisesOfBlock(operation, path);
    exercises.insert(
      _insertionIndex(operation, path, exercises.length),
      _requiredObject(operation, 'exercise', path),
    );
  }

  void _replaceExercise(Map<String, dynamic> operation, String path) {
    final List<dynamic> exercises = _exercisesOfBlock(operation, path);
    exercises[_exerciseIndex(exercises, operation, path)] = _requiredObject(
      operation,
      'with',
      path,
    );
  }

  void _updateExercise(Map<String, dynamic> operation, String path) {
    final List<dynamic> exercises = _exercisesOfBlock(operation, path);
    final Map<String, dynamic> exercise =
        exercises[_exerciseIndex(exercises, operation, path)]
            as Map<String, dynamic>;
    final Map<String, dynamic> changes = _requiredChanges(
      operation,
      path,
      editable: _exerciseKeys,
    );
    if (changes.containsKey('plannedSets')) {
      exercise.removeWhere((key, _) => _uniformSetKeys.contains(key));
    } else if (changes.keys.any(_uniformSetKeys.contains)) {
      exercise.remove('plannedSets');
    }
    if (changes.containsKey('reps')) exercise.remove('durationSeconds');
    if (changes.containsKey('durationSeconds')) exercise.remove('reps');
    _merge(exercise, changes);
  }

  void _moveExercise(Map<String, dynamic> operation, String path) {
    if (operation['position'] == null) {
      throw ArgumentError('$path.position is required');
    }
    final List<dynamic> exercises = _exercisesOfBlock(operation, path);
    final Object? movedExercise = exercises.removeAt(
      _exerciseIndex(exercises, operation, path),
    );
    exercises.insert(
      _insertionIndex(operation, path, exercises.length),
      movedExercise,
    );
  }

  void _removeExercise(Map<String, dynamic> operation, String path) {
    final List<dynamic> exercises = _exercisesOfBlock(operation, path);
    exercises.removeAt(_exerciseIndex(exercises, operation, path));
  }

  List<dynamic> _exercisesOfBlock(
    Map<String, dynamic> operation,
    String path,
  ) =>
      (_blocks[_blockIndex(operation, path)]
              as Map<String, dynamic>)['exercises']
          as List<dynamic>;

  int _blockIndex(Map<String, dynamic> operation, String path) {
    final Object? reference = operation['block'];
    if (reference is int) {
      if (reference < 1 || reference > _blocks.length) {
        throw ArgumentError(
          '$path.block $reference is out of range 1 to ${_blocks.length}',
        );
      }
      return reference - 1;
    }
    if (reference is! String) {
      throw ArgumentError(
        '$path.block must be a block title or its 1-based number',
      );
    }
    return _indexOfUniquelyNamed(
      _blocks.cast<Map<String, dynamic>>(),
      key: 'title',
      wanted: reference,
      path: '$path.block',
    );
  }

  int _exerciseIndex(
    List<dynamic> exercises,
    Map<String, dynamic> operation,
    String path,
  ) {
    final Object? reference = operation['exercise'];
    if (reference is! String) {
      throw ArgumentError('$path.exercise must be an exercise name');
    }
    return _indexOfUniquelyNamed(
      exercises.cast<Map<String, dynamic>>(),
      key: 'name',
      wanted: reference,
      path: '$path.exercise',
    );
  }

  int _indexOfUniquelyNamed(
    List<Map<String, dynamic>> candidates, {
    required String key,
    required String wanted,
    required String path,
  }) {
    final List<int> matchingIndexes = [
      for (final (index, candidate) in candidates.indexed)
        if (_sameText(candidate[key], wanted)) index,
    ];
    if (matchingIndexes.length == 1) return matchingIndexes.single;
    final String available = candidates
        .map((candidate) => '"${candidate[key]}"')
        .join(', ');
    if (matchingIndexes.isEmpty) {
      throw ArgumentError('$path "$wanted" not found; available: $available');
    }
    throw ArgumentError(
      '$path "$wanted" matches ${matchingIndexes.length} entries; '
      'available: $available',
    );
  }

  bool _sameText(Object? candidate, String wanted) =>
      candidate is String &&
      candidate.trim().toLowerCase() == wanted.trim().toLowerCase();

  int _insertionIndex(
    Map<String, dynamic> operation,
    String path,
    int countBeforeInsert,
  ) {
    final Object? position = operation['position'];
    if (position == null) return countBeforeInsert;
    if (position is! int || position < 1 || position > countBeforeInsert + 1) {
      throw ArgumentError(
        '$path.position must be a whole number from 1 to '
        '${countBeforeInsert + 1}',
      );
    }
    return position - 1;
  }

  Map<String, dynamic> _requiredObject(
    Map<String, dynamic> operation,
    String key,
    String path,
  ) {
    final Object? value = operation[key];
    if (value is! Map<String, dynamic>) {
      throw ArgumentError('$path.$key must be an object');
    }
    return value;
  }

  Map<String, dynamic> _requiredChanges(
    Map<String, dynamic> operation,
    String path, {
    required Set<String> editable,
  }) {
    final Map<String, dynamic> changes = _requiredObject(
      operation,
      'changes',
      path,
    );
    for (final String key in changes.keys) {
      if (!editable.contains(key)) {
        throw ArgumentError(
          '$path.changes.$key cannot be changed here; '
          'editable: ${editable.join(', ')}',
        );
      }
    }
    return changes;
  }

  void _merge(Map<String, dynamic> target, Map<String, dynamic> changes) {
    for (final MapEntry<String, dynamic> change in changes.entries) {
      if (change.value == null) {
        target.remove(change.key);
      } else {
        target[change.key] = change.value;
      }
    }
  }
}
