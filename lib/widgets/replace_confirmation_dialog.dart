import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Confirms a destructive in-session exercise replacement when logged sets
/// would be discarded. Returns `true` if the user confirms, `false` otherwise.
///
/// [affectedBlockCount] is the number of round-blocks the replacement
/// touches; the message clarifies the cross-round impact when relevant.
Future<bool> confirmReplaceWithLogs(
  BuildContext context, {
  required int loggedSetCount,
  required int affectedBlockCount,
}) => context.confirm(
  title: 'Replace exercise?',
  message: _message(loggedSetCount, affectedBlockCount),
  actionLabel: 'Replace',
  isDestructive: true,
);

String _message(int loggedSetCount, int affectedBlockCount) {
  final setLabel = loggedSetCount == 1 ? 'set' : 'sets';
  if (affectedBlockCount <= 1) {
    return 'Replacing will discard $loggedSetCount logged $setLabel.';
  }
  final roundLabel = affectedBlockCount == 1 ? 'round' : 'rounds';
  return 'Replacing will discard $loggedSetCount logged $setLabel '
      'across $affectedBlockCount $roundLabel.';
}
