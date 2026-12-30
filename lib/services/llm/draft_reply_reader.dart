import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/services/llm/llm_response_parser.dart';

const _log = ELogger('DraftReplyReader');

/// The coach's answer to a draft change, as far as it has arrived.
class const DraftReply({
  /// The changes that are fully written. While the reply is still arriving, a
  /// finished change that could not be read is left out.
  final List<DraftChange> changes = const [],

  /// The draft row the coach is writing a change for right now.
  final int? rowUnderway,

  /// Every change is here and could be read.
  final bool isComplete = false,
});

/// Reads the coach's `{"edits": [ ... ]}` while it is still being written.
class DraftReplyReader() {
  static final _exerciseAction = RegExp(
    r'"action"\s*:\s*"(adjust|replace|remove|move)"',
  );

  /// The digits only count once something follows them: "1" may become "12".
  static final _row = RegExp(r'"row"\s*:\s*(\d+)\s*[,}]');

  final _text = StringBuffer();
  final _unfinishedEdit = StringBuffer();
  final List<DraftChange> _changes = [];
  var _depth = 0;
  var _isInString = false;
  var _isEscaped = false;
  int? _rowUnderway;

  DraftReply get soFar =>
      DraftReply(changes: List.of(_changes), rowUnderway: _rowUnderway);

  /// Takes in the next [piece]. True when [soFar] says something new.
  bool add(String piece) {
    _text.write(piece);
    final changeCount = _changes.length;
    final rowBefore = _rowUnderway;
    for (final character in piece.split('')) {
      _readCharacter(character);
    }
    if (_unfinishedEdit.isNotEmpty) {
      final written = _unfinishedEdit.toString();
      _rowUnderway = _exerciseAction.hasMatch(written)
          ? int.tryParse(_row.firstMatch(written)?.group(1) ?? '')
          : null;
    }
    return _changes.length != changeCount || _rowUnderway != rowBefore;
  }

  /// The whole reply, read strictly.
  ///
  /// Throws [LlmException] when it broke off, changes nothing, or has a change
  /// that cannot be read.
  DraftReply complete() {
    _log.log('Change reply: $_text');
    return DraftReply(
      changes: const LlmResponseParser().parseDraftChanges(_text.toString()),
      isComplete: true,
    );
  }

  void _readCharacter(String character) {
    // An edit is an object inside the list inside the reply's own object.
    final opensEdit = !_isInString && character == '{' && _depth == 2;
    if (opensEdit || _unfinishedEdit.isNotEmpty) {
      _unfinishedEdit.write(character);
    }
    if (_isInString) {
      if (_isEscaped) {
        _isEscaped = false;
      } else if (character == r'\') {
        _isEscaped = true;
      } else if (character == '"') {
        _isInString = false;
      }
      return;
    }
    switch (character) {
      case '"':
        _isInString = true;
      case '{' || '[':
        _depth++;
      case '}' || ']':
        _depth--;
        if (_depth == 2 && _unfinishedEdit.isNotEmpty) _finishEdit();
    }
  }

  void _finishEdit() {
    try {
      _changes.addAll(
        const LlmResponseParser().parseDraftChanges(
          '{"edits": [$_unfinishedEdit]}',
        ),
      );
    } on LlmException {
      // Shown progress skips it; [complete] reads it again and throws.
    }
    _unfinishedEdit.clear();
    _rowUnderway = null;
  }
}
