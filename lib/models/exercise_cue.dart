import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';

/// A library exercise's cues say how to move, never how much: every plan sets
/// its own reps, sets and time, so a count in a cue soon contradicts one.
abstract final class ExerciseCue() {
  static const rule =
      'Say how to move, never how many or how long: no counts of reps, sets, '
      'circles, breaths or seconds, in digits or words.';

  static final _count = RegExp(
    // A number, or the first of a range of them.
    r'(?<![\w/.])'
    r'(?:\d+(?:\.\d+)?|two|three|four|five|six|seven|eight|nine|ten|eleven|'
    r'twelve|fifteen|twenty|thirty|forty|fifty|sixty|ninety)'
    r'(?![\w/]|\.\d)'
    // Angles, loads, distances and body parts are not counts.
    r'(?!(?:\s*(?:-|–|to)\s*\d+(?:\.\d+)?)?[\s-]*'
    r'(?:°|%|(?:degrees?|lbs?|kg|cm|inch(?:es)?|o.clock|hands?|handed|feet|'
    r'foot|knees?|arms?|legs?|fingers?|elbows?|heels?|toes?)\b))'
    r'|\b(?:twice|thrice|a couple of (?:breaths|reps|seconds|times)|'
    r'one (?:slow |full |deep )?(?:breath|second|minute))\b',
    caseSensitive: false,
  );

  static bool statesCount(String cue) => _count.hasMatch(cue);

  /// [cues] as given. Throws [ArgumentError], naming [owner], when one states
  /// a count, so that whoever wrote it can reword it.
  static List<String> requireWithoutCounts(List<String> cues, String owner) {
    final String? counted = cues.firstWhereOrNull(statesCount);
    if (counted == null) return cues;
    throw ArgumentError('$owner has a count in "$counted". $rule');
  }

  static List<String> withoutCounts(List<String> cues) =>
      cues.whereL((cue) => !statesCount(cue));
}
