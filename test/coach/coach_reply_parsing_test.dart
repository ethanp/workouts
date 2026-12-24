import 'dart:convert';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/services/llm/llm_response_parser.dart';

const _parser = LlmResponseParser();

String _sessionOf(List<Map<String, Object?>> exercises) => jsonEncode({
  'title': 'Strength',
  'goal': 'Build strength',
  'reason': 'Simple progression.',
  'blocks': [
    {
      'title': 'Main',
      'type': 'strength',
      'estimatedMinutes': 20,
      'exercises': exercises,
    },
  ],
});

String _cueEdit(Object? edit) => jsonEncode({'edit': edit});

void main() {
  test('a session is read, tolerating words the app does not know', () {
    final session = _parser.parseWorkoutResponse(
      _sessionOf([
        {
          'name': 'Chest Press Machine',
          'prescription': '1 x 8 @ 22.5 kg',
          'modality': 'reps',
          'setMetricsStyle': 'repsAndWeight',
          'plannedSets': [
            {'reps': 8, 'weightKg': 22.5},
          ],
        },
        {
          'name': 'Dead Hang',
          'prescription': '3 x 30s',
          'modality': 'durationOnly',
          'setMetricsStyle': 'reps',
          'looksAfter': 'core',
        },
      ]),
    );

    expect(session.title, 'Strength');
    final [press, deadHang] = session.blocks.single.exercises;
    expect(press.setMetricsStyle, ExerciseSetMetricsStyle.repsAndWeight);
    expect(press.plannedSets, hasLength(1));
    expect(deadHang.modality, ExerciseModality.reps);
    expect(deadHang.setMetricsStyle, isNull);
    expect(deadHang.looksAfter, ['core']);
  });

  test('a reply that cannot be read fails', () {
    for (final unreadable in [
      '[]',
      jsonEncode({'blocks': 'bad'}),
      '{not json',
    ]) {
      expect(
        () => _parser.parseWorkoutResponse(unreadable),
        throwsA(isA<LlmException>()),
        reason: unreadable,
      );
    }
  });

  group('a form cue edit', () {
    test('is absent when the answer was not about form', () {
      expect(_parser.parseFormCueResponse(_cueEdit(null)), isNull);
    });

    test('changes just the cue it replaces', () {
      final edit = _parser.parseFormCueResponse(
        _cueEdit({
          'cue': 'Keep both forearms against the wall as you slide.',
          'replaces': 'Keep forearms against the wall.',
        }),
      )!;
      expect(
        edit.applyTo(['Keep forearms against the wall.', 'Exhale slowly.']),
        ['Keep both forearms against the wall as you slide.', 'Exhale slowly.'],
      );
      expect(
        () => edit.applyTo(['Rest the full forearm against the wall.']),
        throwsStateError,
      );
    });

    test('added twice is stored once', () {
      const edit = ExerciseCueEdit(cue: 'Keep your ribs down.', replaces: null);
      final updated = edit.applyTo(['Exhale slowly.'])!;
      expect(updated, ['Exhale slowly.', 'Keep your ribs down.']);
      expect(edit.applyTo(updated), isNull);
    });

    test('is refused when long or multiline', () {
      for (final cue in [
        'a' * (ExerciseCueEdit.maxCharacters + 1),
        'One.\nTwo.',
      ]) {
        expect(
          () => _parser.parseFormCueResponse(
            _cueEdit({'cue': cue, 'replaces': null}),
          ),
          throwsA(isA<LlmException>()),
        );
      }
    });
  });
}
