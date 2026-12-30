import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/care_area.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The heading that answers "why am I doing this?" on an exercise: its kind of
/// training and what it looks after.
class const ExerciseWhy({required final WorkoutExercise exercise})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: ELayout.spaceXs,
      children: [
        Text('Why am I doing this?', style: EText.sectionTitle),
        if (exercise.trainingKind case final kind?)
          Text(kind.label, style: EText.label.medium),
        if (exercise.looksAfterSentence case final sentence?)
          Text(sentence, style: EText.body.small),
      ],
    );
  }
}

/// An exercise's [ExerciseWhy], opened from the exercise library.
class const ExerciseWhySheet({required final WorkoutExercise exercise})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(ELayout.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ELayout.spaceMd,
          children: [
            Text(exercise.name, style: EText.sectionTitle),
            if (exercise.trainingKind != null || exercise.looksAfter.isNotEmpty)
              ExerciseWhy(exercise: exercise)
            else
              Text('Not part of the training mix.', style: EText.body.small),
          ],
        ),
      ),
    );
  }
}

extension LooksAfterSentence on WorkoutExercise {
  /// "Looks after x, y and z.", or null when nobody has said what it looks
  /// after.
  String? get looksAfterSentence {
    if (looksAfter.isEmpty) return null;
    final List<String> areas = [
      for (final CareArea area in looksAfter) area.label.toLowerCase(),
    ];
    final String inWords = areas.length == 1
        ? areas.single
        : '${areas.sublist(0, areas.length - 1).join(', ')} and ${areas.last}';
    return 'Looks after $inWords.';
  }
}
