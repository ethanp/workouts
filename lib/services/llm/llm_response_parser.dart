import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/exercise_cue.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/exercise_replacement_suggestion.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/muscle_group.dart';
import 'package:workouts/models/training_influence.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

const _log = ELogger('LlmResponseParser');

/// Reads the coach's replies, each the JSON text [LlmProxy] returns.
class const LlmResponseParser() {
  ExerciseCueEdit? parseFormCueResponse(String reply) {
    final parsed = _jsonObjectFromText(reply, 'Form cue edit');
    if (parsed.containsKey('edit') && parsed['edit'] == null) return null;

    final edit = jsonMapFromObject(parsed['edit']);
    final cue = edit?['cue'];
    final replaces = edit?['replaces'];
    if (cue is! String ||
        cue.trim().isEmpty ||
        cue.trim().length > ExerciseCueEdit.maxCharacters ||
        cue.trim().contains(RegExp(r'[\r\n]')) ||
        !edit!.containsKey('replaces') ||
        (replaces != null &&
            (replaces is! String || replaces.trim().isEmpty))) {
      throw LlmException('Invalid form cue edit');
    }
    if (ExerciseCue.statesCount(cue)) return null;
    return ExerciseCueEdit(cue: cue.trim(), replaces: replaces as String?);
  }

  /// Cardio and sauna blocks and exercises are dropped even though the prompt
  /// forbids them. Throws [LlmException] when the reply is not a session or
  /// nothing is left of it.
  LlmWorkoutSession parseWorkoutResponse(String reply) {
    _log.log('Raw LLM content: $reply');
    final parsed = _jsonObjectFromText(reply, 'LLM workout content');

    final LlmWorkoutSession session;
    try {
      session = LlmWorkoutSession.fromJson(parsed);
    } catch (error, stack) {
      _log.error('Could not read the session: $error', null, stack);
      throw LlmException('LLM reply is not a session: $error');
    }

    final blocks = [
      for (final block in session.blocks)
        if (!block.isCardioOrSauna)
          block.copyWith(
            exercises: block.exercises
                .where((exercise) => !exercise.isCardioOrSauna)
                .toList(),
          ),
    ].where((block) => block.exercises.isNotEmpty).toList();
    if (session.savedWorkout.trim().isEmpty) {
      if (blocks.isEmpty) throw LlmException('LLM reply has no exercises');
      if (session.title.trim().isEmpty) {
        throw LlmException('LLM reply has no title');
      }
    }
    return session.copyWith(blocks: blocks);
  }

  /// The changes in [reply], the coach's own words `{"edits": [ ... ]}`.
  /// Cardio and sauna work are left out.
  ///
  /// Throws [LlmException] when no change is left, or when any cannot be
  /// read: part of what was asked must not pass for all of it.
  List<DraftChange> parseDraftChanges(String reply) {
    final parsed = _jsonObjectFromText(reply, 'LLM draft changes');
    final changes = [
      for (final edit in parsed['edits'] as List<dynamic>? ?? const [])
        if (jsonMapFromObject(edit) case final fields?) ?_draftChange(fields),
    ];
    if (changes.isEmpty) throw LlmException('LLM reply changes nothing');
    return changes;
  }

  DraftChange? _draftChange(Map<String, dynamic> fields) {
    final row = (fields['row'] as num?)?.toInt();
    final afterRow = (fields['afterRow'] as num?)?.toInt();
    final LlmExercise? exercise;
    final ExercisePatch? patch;
    try {
      final proposed = jsonMapFromObject(fields['exercise']);
      // A replacement may leave out what the row keeps.
      exercise = proposed == null
          ? null
          : LlmExercise.fromJson({'prescription': '', ...proposed});
      patch = fields['action'] == 'adjust'
          ? ExercisePatch.fromJson(
              jsonMapFromObject(fields['changes']),
              set: fields['set'],
            )
          : null;
    } catch (error) {
      throw LlmException('Could not read a change: $error');
    }
    if (exercise?.isCardioOrSauna ?? false) return null;
    return switch (fields['action']) {
      'adjust' when row != null && patch != null => AdjustRow(row, patch),
      'replace' when row != null && exercise != null => ReplaceRow(
        row,
        exercise,
      ),
      'remove' when row != null => RemoveRow(row),
      'add' when afterRow != null && exercise != null => AddRow(
        afterRow,
        exercise,
        newBlock: _newBlock(fields),
      ),
      'blockTitle' when row != null && _words(fields['title']) != null =>
        RenameBlock(row, _words(fields['title'])!),
      'session' => DescribeSession(
        title: _words(fields['title']),
        reason: _words(fields['reason']),
      ),
      'move' when row != null && afterRow != null => MoveRow(
        row,
        afterRow,
        newBlock: _newBlock(fields),
      ),
      'rounds' when row != null && fields['rounds'] is num => RepeatBlock(
        row,
        (fields['rounds'] as num).toInt(),
      ),
      _ => throw LlmException('Could not read a change: $fields'),
    };
  }

  NewDraftBlock? _newBlock(Map<String, dynamic> fields) {
    final String? title = _words(fields['newBlock']);
    if (title == null) return null;
    return NewDraftBlock(
      title,
      type: WorkoutBlockType.values.asNameMap()[fields['blockType']],
    );
  }

  /// Null for anything but text that says something.
  String? _words(Object? given) =>
      given is String && given.trim().isNotEmpty ? given.trim() : null;

  TrainingInfluence parseInfluenceResponse(
    String reply, {
    required String id,
    required String name,
  }) {
    final parsed = _jsonObjectFromText(reply, 'LLM influence content');

    final description = parsed['description'] as String;

    return TrainingInfluence(
      id: id,
      name: name,
      description: description,
      principles: stringListFromObject(parsed['principles']),
      isActive: true,
    );
  }

  String parseLocationEquipmentResponse(String reply) {
    final parsed = _jsonObjectFromText(reply, 'LLM equipment content');
    return parsed['equipment'] as String;
  }

  /// Parses the replacement-suggestions response into in-memory suggestions.
  ///
  /// Suggestions referencing a `library_exercise_id` are resolved against
  /// [libraryById]; unresolved ids are dropped (defensive — the caller's
  /// library may differ from what the model saw). Suggestions without a
  /// library id are constructed as fresh [WorkoutExercise]s with new UUIDs.
  List<ExerciseReplacementSuggestion> parseReplacementSuggestionsResponse(
    String reply, {
    required Map<String, WorkoutExercise> libraryById,
  }) {
    try {
      final parsed = _jsonObjectFromText(
        reply,
        'LLM replacement suggestions content',
      );
      final suggestionsJson =
          parsed['suggestions'] as List<dynamic>? ?? const [];

      return suggestionsJson
          .map(jsonMapFromObject)
          .whereType<Map<String, dynamic>>()
          .map(
            (suggestionJson) =>
                _trySuggestion(suggestionJson, libraryById: libraryById),
          )
          .whereType<ExerciseReplacementSuggestion>()
          .toList();
    } catch (error) {
      _log.error('Failed to parse replacement suggestions: $error');
      return const [];
    }
  }

  Map<String, dynamic> _jsonObjectFromText(String text, String label) {
    try {
      final decoded = jsonDecode(text);
      final jsonObject = jsonMapFromObject(decoded);
      if (jsonObject == null) {
        throw LlmException('$label must be a JSON object');
      }
      return jsonObject;
    } on LlmException {
      rethrow;
    } catch (error) {
      throw LlmException('Failed to decode $label: $error');
    }
  }

  ExerciseReplacementSuggestion? _trySuggestion(
    Map<String, dynamic> suggestionJson, {
    required Map<String, WorkoutExercise> libraryById,
  }) {
    final reason = suggestionJson.stringOrEmpty('reason').trim();
    final libraryId = suggestionJson['library_exercise_id'] as String?;

    if (libraryId != null && libraryId.isNotEmpty) {
      final libraryExercise = libraryById[libraryId];
      if (libraryExercise == null) return null;
      return ExerciseReplacementSuggestion(
        exercise: libraryExercise,
        reason: reason,
        isFromLibrary: true,
      );
    }

    final newExercise = _tryNewExerciseFromJson(suggestionJson);
    if (newExercise == null) return null;
    return ExerciseReplacementSuggestion(
      exercise: newExercise,
      reason: reason,
      isFromLibrary: false,
    );
  }

  WorkoutExercise? _tryNewExerciseFromJson(Map<String, dynamic> json) {
    final name = (json['name'] as String?)?.trim();
    if (name == null || name.isEmpty) return null;

    final modalityName = json['modality'] as String?;
    final modality = ExerciseModality.values.firstWhere(
      (candidate) => candidate.name == modalityName,
      orElse: () => ExerciseModality.reps,
    );

    final setMetricsStyleName = json['set_metrics_style'] as String?;
    final setMetricsStyle = ExerciseSetMetricsStyle.values.firstWhere(
      (candidate) => candidate.name == setMetricsStyleName,
      orElse: () => ExerciseSetMetricsStyle.repsOnly,
    );

    final equipment = (json['equipment'] as String?)?.trim();

    return WorkoutExercise(
      id: const Uuid().v4(),
      name: name,
      modality: modality,
      prescription: json['prescription'] as String,
      targetSets: (json['target_sets'] as int?) ?? 1,
      equipment: (equipment == null || equipment.isEmpty) ? null : equipment,
      cues: stringListFromObject(json['cues']),
      setMetricsStyle: setMetricsStyle,
      sidedness: Sidedness.fromName(json['sidedness'] as String?),
      muscleGroup: MuscleGroup.fromName(json['muscle_group'] as String?),
    );
  }
}
