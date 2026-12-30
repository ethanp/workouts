class const ExerciseCueEdit({
  required final String cue,
  required final String? replaces,
}) {
  static const maxCharacters = 160;

  List<String>? applyTo(List<String> cues) {
    if (cues.any(
      (existing) => existing.trim().toLowerCase() == cue.toLowerCase(),
    )) {
      return null;
    }
    final original = replaces;
    if (original == null) return [...cues, cue];

    final index = cues.indexOf(original);
    if (index == -1) throw StateError('The original form cue has changed');
    return [...cues]..[index] = cue;
  }
}
