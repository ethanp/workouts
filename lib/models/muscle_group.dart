import 'package:ethan_utils/ethan_utils.dart';

/// The part of the body an exercise mainly trains, read from the exercise's
/// name because the library stores no muscle data.
///
/// Declaration order is matching order: the first group whose [_namePattern]
/// is found in the name wins. That is what settles names that mention two
/// groups, so "Chest-supported Row" is back and "Doorway pec stretch at
/// shoulder height" is chest.
enum MuscleGroup(final String _namePattern) {
  core(
    r'\bplank|dead bug|bird dog|crunch|sit-?ups?\b|curl-ups?\b|pelvic tilt|'
    r'hollow|russian twist|pallof|\babs?\b|\babdominal|oblique|wood-?chop|'
    r'roll-?out|mountain climber|side bridge|toes[- ]to[- ]bar|v-ups?\b|'
    r'(leg|knee) raise',
  ),
  neck(
    r'\bneck\b|cervical|\bchin (nod|retraction|tuck)|levator|'
    r'trapezius stretch',
  ),
  calvesAndFeet(
    r'\bcal(f|ves)\b|\bankle|tibialis|short foot|\btoe (flexion|raise|yoga)|'
    r'heel raise|knee-to-wall',
  ),
  legs(
    r'squat|lunge|\bleg (press|curl|extension)|deadlift|glute|hamstring|'
    r'nordic|\bquads?\b|\bhip\b|adductor|abductor|step-?ups?\b|wall sit|'
    r'good morning|kettlebell swing|figure-four|rock-backs?\b',
  ),
  arms(
    r'\bbiceps?\b|\btriceps?\b|\bcurls?\b|\belbow|\bwrist|skull ?crusher|'
    r'push-?down|close[- ]grip (bench|barbell|push)',
  ),
  back(
    r'(?<!upright )\brows?\b|pull-?down|pull-?ups?\b|chin-?ups?\b|\blats?\b|'
    r'pull-?over|shrug|back extension|superman|thoracic|open[- ]book|'
    r'thread the needle|cat-(camel|cow)',
  ),
  chest(
    r'\bchest\b|\bpec(s|toral|toralis)?\b|bench press|floor press|'
    r'(incline|decline|flat|dumbbell|barbell|machine) press|'
    r'\b(incline|decline) (dumbbell|barbell|machine|smith machine) press|'
    r'(?<!pike )push-?ups?\b|(?<!reverse |rear delt )\bfl(y|ye|yes|ies)\b|'
    r'\bdips?\b',
  ),
  shoulders(
    r'shoulder|(lateral|front) raise|overhead press|military press|arnold|'
    r'\bdelts?\b|deltoid|face pull|reverse fl(y|ye|yes|ies)\b|serratus|'
    r'wall slide|upright row|rotator|(external|internal) rotation|'
    r'pike push-?up|landmine press',
  ),

  /// Everything no other group claims: cardio, breathing, sauna.
  other(r'');

  factory ofExerciseNamed(String exerciseName) => values.firstWhere(
    (muscleGroup) => RegExp(
      muscleGroup._namePattern,
      caseSensitive: false,
    ).hasMatch(exerciseName),
  );

  String get label =>
      this == calvesAndFeet ? 'Calves & feet' : nameAsCapitalizedWords;
}
