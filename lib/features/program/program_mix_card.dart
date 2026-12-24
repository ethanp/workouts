import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/training_kind.dart';

/// The kinds of training in the plan and what each looks after. It leaves out
/// when each was last done: keeping them balanced is the app's job, so a date
/// here gives the person nothing to act on.
class const ProgramMixCard() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ESettingsSection(
      title: 'The mix',
      children: [
        _note('Today picks from these for you. None is owed.'),
        ESettingsCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, kind) in TrainingKind.values.indexed) ...[
                if (index > 0) _divider(),
                _kindRow(kind),
              ],
            ],
          ),
        ),
        _note(
          'Cardio is recorded on the Watch. The aim is about '
          '${CardioPointsWeek.goalPoints} cardio points over 7 days. Harder '
          'minutes earn more, easier ones less.',
        ),
      ],
    );
  }

  Widget _note(String sentence) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
    child: Text(sentence, style: EText.caption),
  );

  Widget _divider() => const Divider(
    height: 1,
    thickness: 0.5,
    indent: ELayout.spaceMd,
    color: EColors.border,
  );

  Widget _kindRow(TrainingKind kind) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: ELayout.spaceMd,
      vertical: ELayout.spaceSm,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(kind.label, style: EText.label.medium),
        Text(
          'Looks after ${kind.looksAfterLabel}',
          style: EText.body.small.muted,
        ),
      ],
    ),
  );
}
