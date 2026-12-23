import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/services/llm/draft_reply_reader.dart';
import 'package:workouts/services/llm/llm_errors.dart';

void main() {
  final reply = jsonEncode({
    'edits': [
      {
        'action': 'adjust',
        'row': 12,
        'changes': {'reps': 8},
      },
      {
        'action': 'replace',
        'row': 3,
        'exercise': {
          'name': r'Reach } and ] "hold" \ {',
          'cues': ['{', '['],
        },
      },
      {'action': 'blockTitle', 'row': 3, 'title': 'Balance'},
    ],
  });

  /// Every distinct state while [text] arrives [size] characters at a time.
  List<DraftReply> statesOf(String text, {required int size}) {
    final reader = DraftReplyReader();
    return [
      for (var start = 0; start < text.length; start += size)
        if (reader.add(
          text.substring(start, (start + size).clamp(0, text.length)),
        ))
          reader.soFar,
    ];
  }

  test('each edit counts once its last brace is in, however it is cut', () {
    for (final size in [1, 2, 7, 50, reply.length]) {
      expect(
        statesOf(reply, size: size).last.changes,
        hasLength(3),
        reason: 'pieces of $size',
      );
    }
  });

  test('the row under way is known only once its number is whole', () {
    final rows = statesOf(
      reply,
      size: 1,
    ).map((state) => state.rowUnderway).nonNulls;
    // Never 1, the first digit of 12; a block title marks no exercise.
    expect(rows, [12, 3]);
  });

  test('a reply that breaks off cannot be completed', () {
    final reader = DraftReplyReader()
      ..add(reply.substring(0, reply.length - 2));
    expect(reader.soFar.changes, hasLength(3));
    expect(reader.complete, throwsA(isA<LlmException>()));
  });

  test('an edit that cannot be read is skipped, then refused', () {
    final reader = DraftReplyReader();
    reader.add(
      '{"edits": [{"action": "dance"}, {"action": "remove", "row": 1}]}',
    );
    expect(reader.soFar.changes.single, isA<RemoveRow>());
    expect(reader.complete, throwsA(isA<LlmException>()));
  });
}
