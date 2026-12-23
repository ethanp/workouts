import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/draft_update.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The whole plan: every exercise with its numbers, tapped to change it.
class const DraftPlanView({
  required final TodayReady today,
  required final Map<DraftPosition, DraftMark> marks,

  /// The change in words under way. Until it ends nothing can be tapped, and
  /// rows it has not reached are dimmed.
  final DraftUpdate? update,
  required final ValueChanged<DraftPosition> onExerciseSelected,
  required final ValueChanged<int> onExerciseAdded,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // A lift's history is said once, under its first row.
    final explained = <String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceMd,
      children: [
        for (final (blockIndex, block) in today.template.blocks.indexed)
          _block(blockIndex, block, explained),
      ],
    );
  }

  Widget _block(int blockIndex, WorkoutBlock block, Set<String> explained) =>
      ECard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    block.rounds > 1
                        ? '${block.title}, ${block.rounds} rounds'
                        : block.title,
                    style: EText.cardTitle,
                  ),
                ),
                Text(
                  '${block.targetDuration.inMinutes} min',
                  style: EText.caption,
                ),
              ],
            ),
            ELayout.vSpace.xs,
            for (final (index, exercise) in block.exercises.indexed)
              _exerciseRow(
                DraftPosition(blockIndex, index),
                exercise,
                explained.add(exercise.name)
                    ? today.mainLifts.firstWhereOrNull(
                        (lift) => lift.exerciseName == exercise.name,
                      )
                    : null,
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: update == null
                    ? () => onExerciseAdded(blockIndex)
                    : null,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add exercise'),
              ),
            ),
          ],
        ),
      );

  Widget _exerciseRow(
    DraftPosition position,
    WorkoutExercise exercise,
    MainLift? lift,
  ) {
    final mark = marks[position];
    final isUnderway = update?.positionUnderway == position;
    return InkWell(
      onTap: update == null ? () => onExerciseSelected(position) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              width: 3,
              color: mark == null ? Colors.transparent : EColors.accentGlow,
            ),
          ),
        ),
        child: Row(
          children: [
            ELayout.hSpace.sm,
            Expanded(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: update == null || mark != null || isUnderway
                    ? 1
                    : 0.45,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(exercise.name, style: EText.label.medium),
                    Text(exercise.plan, style: EText.body.small.secondary),
                    if (lift != null)
                      Text(
                        [lift.comparison, ?lift.why].join(' '),
                        style: EText.caption,
                      ),
                  ],
                ),
              ),
            ),
            if (isUnderway)
              ..._changing()
            else if (mark != null) ...[
              ELayout.hSpace.sm,
              Text(
                mark == DraftMark.added ? 'New' : 'Changed',
                style: EText.caption.copyWith(color: EColors.accentGlow),
              ),
            ],
            if (update == null)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: EColors.textMuted,
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _changing() => [
    ELayout.hSpace.sm,
    Text('Changing', style: EText.caption),
    ELayout.hSpace.sm,
    const SizedBox.square(
      dimension: 12,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  ];
}
