import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/exercise_cue_edit.dart';
import 'package:workouts/services/llm/llm_errors.dart';
import 'package:workouts/services/llm/llm_response_parser.dart';

void main() {
  const parser = LlmResponseParser();

  test('a non-form answer has no cue edit', () {
    expect(parser.parseFormCueResponse(_response(null)), isNull);
  });

  test('edits just the targeted cue and keeps unrelated cues in order', () {
    final edit = parser.parseFormCueResponse(
      _response({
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

  test('adding the same clarification twice does not create a duplicate', () {
    const edit = ExerciseCueEdit(cue: 'Keep your ribs down.', replaces: null);
    final updated = edit.applyTo(['Exhale slowly.'])!;
    expect(updated, ['Exhale slowly.', 'Keep your ribs down.']);
    expect(edit.applyTo(updated), isNull);
  });

  test('rejects long or multiline cues', () {
    for (final cue in [
      'a' * (ExerciseCueEdit.maxCharacters + 1),
      'One.\nTwo.',
    ]) {
      expect(
        () => parser.parseFormCueResponse(
          _response({'cue': cue, 'replaces': null}),
        ),
        throwsA(isA<LlmException>()),
      );
    }
  });
}

String _response(Object? edit) => jsonEncode({
  'choices': [
    {
      'message': {
        'content': jsonEncode({'edit': edit}),
      },
    },
  ],
});
