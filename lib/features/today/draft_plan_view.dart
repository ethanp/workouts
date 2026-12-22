import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';

/// The whole plan: every exercise with its numbers, tapped to change it.
class const DraftPlanView({
  required final TodayReady today,
  required final Map<DraftPosition, DraftMark> marks,

  /// Null while the plan cannot be changed.
  final ValueChanged<DraftPosition>? onExerciseSelected,
  final ValueChanged<int>? onExerciseAdded,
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
                onPressed: onExerciseAdded == null
                    ? null
                    : () => onExerciseAdded!(blockIndex),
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
    return InkWell(
      onTap: onExerciseSelected == null
          ? null
          : () => onExerciseSelected!(position),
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
            if (mark != null) ...[
              ELayout.hSpace.sm,
              Text(
                mark == DraftMark.added ? 'New' : 'Changed',
                style: EText.caption.copyWith(color: EColors.accentGlow),
              ),
            ],
            const Icon(Icons.chevron_right, size: 18, color: EColors.textMuted),
          ],
        ),
      ),
    );
  }
}
